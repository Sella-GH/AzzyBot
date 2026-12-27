#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckDefinition', 'LocalCheckRun', 'LocalCheckStamp'

    $script:Every = @('docs', 'workflows', 'powershell', 'shell', 'dockerfiles', 'pester', 'hooks', 'linux', 'build', 'package')

    function script:New-ChangedRepository
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$ChangedPath = @('docs/a.md'))

        $repository = New-Repository 'stamp'
        git -C $repository update-ref refs/remotes/origin/main HEAD
        Add-RepositoryCommit $repository $ChangedPath

        return $repository
    }

    function script:New-Row
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Status = 'PASS', [string]$MaySkip = '')

        [pscustomobject]@{ Step = 'gitleaks'; Status = 'PASS'; MaySkip = '' }
        [pscustomobject]@{ Step = 'Smoke test'; Status = $Status; MaySkip = $MaySkip }
    }

    # Writes the stamp of a run with these parts and rows, which are all that the run chose, and returns the message
    function script:Write-Stamp
    {
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [string]$Repository,
            [object[]]$Row = (New-Row),
            [string[]]$Part = $script:Every,
            [string[]]$PesterFolder = @('tests/scripts'),
            [string]$Base = 'main',
            [pscustomobject]$Before = (Get-LocalCheckState -Root $Repository),
            [pscustomobject]$Definition = (New-TestDefinition)
        )

        $context = New-TestContext $Definition $Repository $Part $PesterFolder $Base
        $context.StepName = $Row.Step

        return (Write-LocalCheckStamp -Context $context -StateBefore $Before -Row $Row).Message
    }

    function script:Get-Stamp
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Repository)

        return Get-LocalCheckStamp -Root $Repository -Commit (git -C $Repository rev-parse HEAD)
    }
}

Describe 'Get-LocalCheckState' {
    It 'reports HEAD, its tree and a clean working tree' {
        $repository = New-Repository 'state' @{ '.gitignore' = 'out/' }
        Set-RepositoryFile $repository 'out/a.txt' 'x'
        $state = Get-LocalCheckState -Root $repository
        $state.Head | Should-BeString (git -C $repository rev-parse HEAD)
        $state.Tree | Should-BeString (git -C $repository rev-parse 'HEAD^{tree}')
        $state.Clean | Should-BeTrue
    }

    It 'reports an untracked, a staged and a changed file as not clean' {
        $repository = New-Repository 'state'
        Set-RepositoryFile $repository 'new.txt' 'x'
        (Get-LocalCheckState -Root $repository).Clean | Should-BeFalse
        git -C $repository add new.txt
        (Get-LocalCheckState -Root $repository).Clean | Should-BeFalse
        git -C $repository commit --quiet --message two
        Set-RepositoryFile $repository 'new.txt' 'y'
        (Get-LocalCheckState -Root $repository).Clean | Should-BeFalse
    }

    It 'is not clean after a change in a submodule that .gitmodules ignores' {
        $repository = New-Repository 'state'
        Add-IgnoredSubmodule $repository
        (Get-LocalCheckState -Root $repository).Clean | Should-BeTrue
        Set-RepositoryFile $repository 'sub/inner.txt' 'other'
        (Get-LocalCheckState -Root $repository).Clean | Should-BeFalse
    }

    It 'is not clean when git status fails' {
        $repository = New-Repository 'state'
        Set-RepositoryFile $repository '.git/index' 'no index'
        $state = Get-LocalCheckState -Root $repository
        $state.Head | Should-BeString (git -C $repository rev-parse HEAD)
        $state.Clean | Should-BeFalse
    }

    It 'has no HEAD in a repository without a commit' {
        $path = Join-Path $TestDrive 'unborn'
        git init --quiet $path
        (Get-LocalCheckState -Root $path).Head | Should-BeEmptyString
    }
}

Describe 'Get-LocalCheckStampPath' {
    It 'is in the Git directory that the worktrees of a clone share' {
        $repository = New-Repository 'general'
        $head = git -C $repository rev-parse HEAD
        $worktree = "$repository-worktree"
        git -C $repository worktree add --quiet --detach $worktree 2> $null
        $path = Get-LocalCheckStampPath -Root $repository -Commit $head
        [System.IO.Path]::GetFullPath($path) |
            Should-BeString ([System.IO.Path]::GetFullPath((Get-LocalCheckStampPath -Root $worktree -Commit $head)))
        $path.Replace('\', '/') | Should-BeLikeString "*/.git/local-check/$head.json" # test-graph: allow-data - The stamp is in the Git directory.
    }

    It 'refuses <_>, which is no full commit name' -ForEach 'HEAD', '../x', 'abc123' {
        { Get-LocalCheckStampPath -Root $Root -Commit $_ } | Should-Throw -ExceptionMessage '*not a full commit name*'
    }
}

Describe 'Write-LocalCheckStamp' {
    It 'writes what a passed run checked' {
        $repository = New-ChangedRepository
        Write-Stamp $repository | Should-BeLikeString 'Stamp written: *'
        $stamp = Get-Stamp $repository
        $stamp.tree | Should-BeString (git -C $repository rev-parse 'HEAD^{tree}')
        $stamp.head | Should-BeString (git -C $repository rev-parse HEAD)
        $stamp.base | Should-BeString 'main'
        $stamp.parts | Should-BeCollection $Every
        $stamp.pester | Should-BeCollection @('tests/scripts')
        @($stamp.skipped) | Should-BeCollection -Count 0
        $stamp.passedAt | Should-HaveType ([System.DateTimeOffset])
        @($stamp.steps)[1].step | Should-BeString 'Smoke test'
        (Get-LocalCheckState -Root $repository).Clean | Should-BeTrue
    }

    It 'writes no stamp when a step ended with <_>' -ForEach 'FAIL', 'SKIP' {
        $repository = New-ChangedRepository
        Write-Stamp $repository (New-Row $_) | Should-BeString 'No stamp: 1 step(s) did not pass: Smoke test.'
        Get-Stamp $repository | Should-BeNull
    }

    It 'writes a stamp that names the step when the project allows the skip' {
        $repository = New-ChangedRepository
        Write-Stamp $repository (New-Row 'SKIP' 'it needs a device') | Should-BeLikeString "Stamp written: *`nSkipped, so name it in the pull request: Smoke test."
        (Get-Stamp $repository).skipped | Should-BeCollection @('Smoke test')
    }

    It 'covers what the run kept, and names it with its commit' {
        $repository = New-ChangedRepository @('src/a.cs')
        $earlier = 'a' * 40
        $repeat = [pscustomobject]@{
            Part = @()
            Pester = @()
            Linux = @()
            Kept = @([pscustomobject]@{ Part = 'build'; Folder = ''; Commit = $earlier })
        }
        $context = New-TestContext (New-TestDefinition) $repository 'build' @() -Repeat $repeat
        $context.StepName = @('gitleaks', 'Smoke test')
        $before = Get-LocalCheckState -Root $repository
        $stamp = Write-LocalCheckStamp -Context $context -StateBefore $before -Row (New-Row)
        $stamp.Message | Should-NotBeLikeString '*Missing*'
        $written = Get-Stamp $repository
        $written.parts | Should-BeCollection @('build')
        @($written.kept).part | Should-BeCollection @('build')
        @($written.kept).commit | Should-BeCollection @($earlier)
    }

    It 'says whether it wrote the stamp, also when a run in another worktree wrote one for the commit' {
        $repository = New-ChangedRepository
        $context = New-TestContext (New-TestDefinition) $repository
        $context.StepName = (New-Row).Step
        $before = Get-LocalCheckState -Root $repository
        (Write-LocalCheckStamp -Context $context -StateBefore $before -Row (New-Row)).Written | Should-BeTrue
        (Write-LocalCheckStamp -Context $context -StateBefore $before -Row (New-Row 'SKIP')).Written | Should-BeFalse
        Get-Stamp $repository | Should-NotBeNull
    }

    It 'writes no stamp when a step of the run left no row' {
        $repository = New-ChangedRepository
        $context = New-TestContext (New-TestDefinition) $repository
        $context.StepName = @('gitleaks', 'Lost', 'Smoke test', 'Clean working tree')
        $before = Get-LocalCheckState -Root $repository
        $stamp = Write-LocalCheckStamp -Context $context -StateBefore $before -Row (New-Row)
        $stamp.Written | Should-BeFalse
        $stamp.Message | Should-BeString 'No stamp: 2 step(s) left no result: Lost, Clean working tree.'
        Get-Stamp $repository | Should-BeNull
    }

    It 'writes no stamp for a failed step that may be skipped' {
        Write-Stamp (New-ChangedRepository) (New-Row 'FAIL' 'it needs a device') | Should-BeLikeString 'No stamp: 1 step(s)*'
    }

    It 'writes no stamp when <Case>' -ForEach @(
        @{ Case = 'the working tree was not clean before the run'; Early = $true; Message = 'No stamp: the working tree held uncommitted changes*' }
        @{ Case = 'the run left a file behind'; Early = $false; Message = 'No stamp: the working tree or HEAD changed during the run*' }
    ) {
        $repository = New-ChangedRepository
        $clean = Get-LocalCheckState -Root $repository
        Set-RepositoryFile $repository 'new.txt' 'x'
        $before = if ($Early) { Get-LocalCheckState -Root $repository } else { $clean }
        Write-Stamp $repository -Before $before | Should-BeLikeString $Message
        Get-Stamp $repository | Should-BeNull
    }

    It 'writes no stamp when HEAD moved during the run' {
        $repository = New-ChangedRepository
        $before = Get-LocalCheckState -Root $repository
        Add-RepositoryCommit $repository @('docs/b.md')
        Write-Stamp $repository -Before $before | Should-BeLikeString 'No stamp: the working tree or HEAD changed during the run*'
    }

    It 'names the parts that the change needs and the run did not have' {
        $repository = New-ChangedRepository @('src/a.cs', 'scripts/a.json')
        $message = Write-Stamp $repository -Part 'docs' -PesterFolder 'tests/scripts/PathGlob'
        $message | Should-BeLikeString "Stamp written: *`nThe run does not cover the change yet. Missing: parts build (the change against origin/main)."
        Write-Stamp $repository | Should-NotBeLikeString '*Missing*'
    }

    It 'does not count a run without the part linux for a change that needs test folders' {
        $repository = New-ChangedRepository @('tests/scripts/A/A.Tests.ps1')
        $folder = 'tests/scripts/A'
        Write-Stamp $repository -Part 'powershell', 'pester' -PesterFolder $folder | Should-BeLikeString '*Missing: parts linux (the change against origin/main).'
        Write-Stamp $repository -Part 'powershell', 'pester', 'linux' -PesterFolder $folder | Should-NotBeLikeString '*Missing*'
    }

    It 'counts a run without the part linux when only documents ask for the test folder' {
        $own = New-TestDefinition @{ Path = @(@{ Pattern = 'docs/*'; Test = 'tests/scripts/A' }) }
        $repository = New-ChangedRepository @('docs/a.md')
        $message = Write-Stamp $repository -Part 'pester' -PesterFolder 'tests/scripts/A' -Definition $own
        $message | Should-BeLikeString 'Stamp written: *'
        $message | Should-NotBeLikeString '*Missing*'
    }

    It 'judges the change against the base of a stacked layer' {
        $repository = New-ChangedRepository @('src/lower.cs')
        git -C $repository update-ref refs/remotes/origin/lower HEAD
        Add-RepositoryCommit $repository @('docs/top.md')
        Write-Stamp $repository -Part @() | Should-BeLikeString '*Missing: parts build*'
        Write-Stamp $repository -Part @() -Base 'lower' | Should-NotBeLikeString '*Missing*'
        (Get-Stamp $repository).base | Should-BeString 'lower'
    }

    It 'keeps the newest 50 stamps' {
        $repository = New-ChangedRepository
        $head = git -C $repository rev-parse HEAD
        $folder = Split-Path -Parent (Get-LocalCheckStampPath -Root $repository -Commit $head)
        $null = New-Item -ItemType Directory -Path $folder
        foreach ($i in 1..55)
        {
            $old = Join-Path $folder ('{0:d40}.json' -f $i)
            Set-Content -LiteralPath $old -Value '{}'
            $time = [System.TimeProvider]::System.GetUtcNow().AddDays(-$i)
            (Get-Item -LiteralPath $old).LastWriteTimeUtc = $time.UtcDateTime
        }
        $null = Write-Stamp $repository
        @(Get-ChildItem -LiteralPath $folder) | Should-BeCollection -Count 50
        Get-Stamp $repository | Should-NotBeNull
    }

    It 'keeps the times of the test files, which lie in a folder beside the stamps' {
        $repository = New-ChangedRepository
        $head = git -C $repository rev-parse HEAD
        $folder = Split-Path -Parent (Get-LocalCheckStampPath -Root $repository -Commit $head)
        $times = Join-Path $folder 'times/pester.json'
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $times)
        Set-Content -LiteralPath $times -Value '{}'
        $time = [System.TimeProvider]::System.GetUtcNow().AddDays(-100)
        (Get-Item -LiteralPath $times).LastWriteTimeUtc = $time.UtcDateTime
        foreach ($i in 1..55)
        {
            Set-Content -LiteralPath (Join-Path $folder ('{0:d40}.json' -f $i)) -Value '{}'
        }
        $null = Write-Stamp $repository
        Test-Path -LiteralPath $times | Should-BeTrue
        @(Get-ChildItem -LiteralPath $folder -File) | Should-BeCollection -Count 50
    }
}

Describe 'Remove-LocalCheckStamp' {
    It 'deletes the stamp of the commit alone and accepts that there is none' {
        $repository = New-ChangedRepository
        $null = Write-Stamp $repository
        $first = git -C $repository rev-parse HEAD
        Add-RepositoryCommit $repository @('docs/b.md')
        $null = Write-Stamp $repository
        Remove-LocalCheckStamp -Root $repository -Commit $first
        Get-LocalCheckStamp -Root $repository -Commit $first | Should-BeNull
        Remove-LocalCheckStamp -Root $repository -Commit $first
        Remove-LocalCheckStamp -Root $repository -Commit ''
        Get-Stamp $repository | Should-NotBeNull
    }
}

Describe 'Get-LocalCheckStamp' {
    BeforeEach {
        $script:Repository = New-ChangedRepository
        Write-Stamp $Repository | Should-BeLikeString 'Stamp written: *'
        $script:File = Get-LocalCheckStampPath -Root $Repository -Commit (git -C $Repository rev-parse HEAD)
    }

    It 'finds nothing in a file with the text <_>' -ForEach 'not json', '{ "tree": "x" }', 'null', '' {
        Set-Content -LiteralPath $File -Value $_
        Get-Stamp $Repository | Should-BeNull
    }

    It 'finds nothing in a stamp without the key <_>' -ForEach 'tree', 'head', 'base', 'parts', 'pester', 'skipped',
    'kept', 'passedAt', 'steps' {
        $stamp = Get-Content -Raw -LiteralPath $File | ConvertFrom-Json
        $stamp.PSObject.Properties.Remove($_)
        $stamp | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $File
        Get-Stamp $Repository | Should-BeNull
    }

    It 'reads the time of the run' {
        ((Get-Stamp $Repository).passedAt - [System.TimeProvider]::System.GetUtcNow()).Duration() |
            Should-BeLessThan ([timespan]::FromMinutes(5))
    }

    It 'finds nothing in a stamp whose time is no time' {
        $stamp = Get-Content -Raw -LiteralPath $File | ConvertFrom-Json
        $stamp.passedAt = 'yesterday'
        $stamp | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $File
        Get-Stamp $Repository | Should-BeNull
    }

    It 'keeps the offset of the time that the file names' {
        $text = [System.IO.File]::ReadAllText($File) -replace '"passedAt": *"[^"]*"', '"passedAt": "2026-01-02T03:04:05+05:00"'
        [System.IO.File]::WriteAllText($File, $text)
        (Get-Stamp $Repository).passedAt.ToString('o') | Should-BeString '2026-01-02T03:04:05.0000000+05:00'
    }

    It 'hides no error but that of a broken file' {
        Mock -ModuleName LocalCheckStamp ConvertFrom-Json { throw [System.InvalidOperationException]::new('a defect') }
        { Get-Stamp $Repository } | Should-Throw -ExceptionMessage 'a defect'
    }

    It 'finds nothing in the stamp of another commit' {
        Add-RepositoryCommit $Repository @('docs/b.md')
        $head = git -C $Repository rev-parse HEAD
        Copy-Item -LiteralPath $File -Destination (Get-LocalCheckStampPath -Root $Repository -Commit $head)
        Get-Stamp $Repository | Should-BeNull
    }
}
