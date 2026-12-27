#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckDefinition', 'LocalCheckRun', 'LocalCheckStamp', 'LocalCheckStatus'

    # A clone on the branch feature whose commit has a stamp, with a check of the text that fails for the title "bad"
    function script:New-StatusRepository
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$Part = @('build'), [string[]]$ChangedPath = @('src/a.cs'), [string]$Skipped = '')

        $check = 'if ($env:PR_TITLE -eq ''bad'') { ''the title is bad''; exit 1 }'
        $repository = New-RepositoryWithOrigin 'status' @{
            'scripts/Test-Attribution.ps1' = $check
            'scripts/Test-DocumentationCoverage.ps1' = 'exit 0'
            'scripts/Test-FrameworkFirst.ps1' = 'exit 0'
            'scripts/Test-TitleLength.ps1' = 'exit 0'
        }
        git -C $repository checkout --quiet -b feature
        Add-RepositoryCommit $repository $ChangedPath
        $row = [pscustomobject]@{ Step = 'Build'; Status = $Skipped ? 'SKIP' : 'PASS'; MaySkip = $Skipped }
        Write-TestStamp $repository $Part $row

        return $repository
    }

    # The stamp of a run that chose the steps of the rows
    function script:Write-TestStamp
    {
        [CmdletBinding()]
        param([string]$Repository, [string[]]$Part, [object[]]$Row)

        $context = New-TestContext (New-TestDefinition) $Repository $Part
        $context.StepName = $Row.Step
        $null = Write-LocalCheckStamp -Context $context -StateBefore (Get-LocalCheckState -Root $Repository) -Row $Row
    }

    # Runs -PostStatus with a pull request whose head is HEAD, or with the changes to it, and returns the exit code and the lines
    function script:Invoke-PostStatus
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Repository, [hashtable]$PullRequest = @{})

        $found = [pscustomobject]@{
            Number = 7
            Title = 'A title'
            Body = ''
            Login = 'someone'
            BaseRef = 'main'
            BaseCommit = (git -C $Repository rev-parse origin/main)
            Head = (git -C $Repository rev-parse HEAD)
        }
        foreach ($key in $PullRequest.Keys)
        {
            $found.$key = $PullRequest[$key]
        }
        Mock -ModuleName LocalCheckStatus Get-OpenPullRequest { $found }.GetNewClosure()
        $saved = $env:LOCAL_CHECK_ROOT
        $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive 'storage'
        try
        {
            $output = @(Invoke-LocalCheckPostStatus -Definition (New-TestDefinition) -Root $Repository 6>&1)
        }
        finally
        {
            $env:LOCAL_CHECK_ROOT = $saved
        }

        return [pscustomobject]@{ ExitCode = $output[-1]; Text = @($output | Select-Object -SkipLast 1) -join "`n" }
    }
}

Describe 'Get-OpenPullRequest' {
    It 'asks for the branch of the repository itself and reads the answer' {
        Mock -ModuleName LocalCheckStatus Invoke-Gh {
            [pscustomobject]@{ ExitCode = 0; Error = ''; Output = '[{"number":7,"title":"T","body":null,"user":{"login":"dependabot[bot]"},"base":{"ref":"main","sha":"b"},"head":{"sha":"h"}}]' }
        }
        $found = Get-OpenPullRequest -Root $Root -Repository 'owner/name' -Branch 'feature/a&b'
        $found.Number | Should-Be 7
        $found.Body | Should-BeEmptyString
        $found.Login | Should-BeString 'dependabot[bot]'
        $found.BaseRef | Should-BeString 'main'
        Should-Invoke Invoke-Gh -ModuleName LocalCheckStatus -Times 1 -Exactly -ParameterFilter { $ArgumentList[1] -eq 'repos/owner/name/pulls?state=open&per_page=100&head=owner%3Afeature%2Fa%26b' }
    }

    It 'throws with the numbers when the branch has several, because one status would count for all' {
        Mock -ModuleName LocalCheckStatus Invoke-Gh {
            [pscustomobject]@{ ExitCode = 0; Error = ''; Output = '[{"number":7,"base":{"ref":"main"}},{"number":9,"base":{"ref":"release"}}]' }
        }
        { Get-OpenPullRequest -Root $Root -Repository 'owner/name' -Branch 'a' } | Should-Throw -ExceptionMessage 'the branch a has 2 open pull requests: 7 into main, 9 into release.*'
    }

    It 'finds none in an empty list and throws when gh fails' {
        Mock -ModuleName LocalCheckStatus Invoke-Gh { [pscustomobject]@{ ExitCode = 0; Error = ''; Output = '[]' } }
        Get-OpenPullRequest -Root $Root -Repository 'owner/name' -Branch 'a' | Should-BeNull
        Mock -ModuleName LocalCheckStatus Invoke-Gh { [pscustomobject]@{ ExitCode = 4; Error = 'not logged in'; Output = '' } }
        { Get-OpenPullRequest -Root $Root -Repository 'owner/name' -Branch 'a' } | Should-Throw -ExceptionMessage '*exit code 4*not logged in*'
    }
}

Describe 'Format-StatusDescription' {
    It 'names the time, the base, the skipped steps and the parts' {
        $stamp = [pscustomobject]@{
            base = 'main'
            passedAt = [System.DateTimeOffset]::new(2026, 1, 2, 5, 4, 0, [timespan]::FromHours(2))
            skipped = @()
            kept = @()
            parts = @('docs', 'build')
        }
        Format-StatusDescription -Stamp $stamp | Should-BeString 'Passed at 2026-01-02 03:04Z against main. Parts: docs, build'
        $stamp.skipped = @('Smoke test')
        Format-StatusDescription -Stamp $stamp | Should-BeString 'Passed at 2026-01-02 03:04Z against main. Skipped: Smoke test. Parts: docs, build'
        $stamp.skipped = @()
        $stamp.kept = @(foreach ($folder in '', 'tests/scripts/A') { [pscustomobject]@{ part = 'docs'; folder = $folder; commit = 'a' } })
        Format-StatusDescription -Stamp $stamp | Should-BeString 'Passed at 2026-01-02 03:04Z against main. Kept from earlier runs: docs. Parts: docs, build'
    }

    It 'cuts a long text to the 140 characters that GitHub allows' {
        $stamp = [pscustomobject]@{
            base = 'main'
            passedAt = [System.DateTimeOffset]::new(2026, 1, 2, 5, 4, 0, [timespan]::FromHours(2))
            skipped = @('Smoke test')
            kept = @()
            parts = @(1..60 | ForEach-Object { "part$_" })
        }
        $text = Format-StatusDescription -Stamp $stamp
        $text.Length | Should-Be 140
        $text | Should-BeLikeString '*Skipped: Smoke test*...'
    }
}

Describe 'Invoke-LocalCheckPostStatus' {
    BeforeAll {
        Mock -ModuleName LocalCheckStatus Find-Gh { 'gh' }
        Mock -ModuleName LocalCheckStatus Get-OriginRepository { 'owner/name' }
        Mock -ModuleName LocalCheckStatus Invoke-Gh { [pscustomobject]@{ ExitCode = 0; Output = ''; Error = '' } }
    }

    It 'posts the status on the checked commit after the checks of the text' {
        $repository = New-StatusRepository
        $head = git -C $repository rev-parse HEAD
        $result = Invoke-PostStatus $repository
        $result.ExitCode | Should-Be 0 -Because $result.Text
        $result.Text | Should-BeLikeString "*Test-Attribution.ps1: PASS*Test-TitleLength.ps1: PASS*Status local-check posted on commit $($head.Substring(0, 12)) of owner/name*"
        Should-Invoke Invoke-Gh -ModuleName LocalCheckStatus -Times 1 -Exactly -ParameterFilter {
            $line = $ArgumentList -join ' '
            $line -like "api --method POST repos/owner/name/statuses/$head -f state=success -f context=local-check -f description=Passed at * against main. Parts: build"
        }
    }

    It 'names a skipped step in the status' {
        $result = Invoke-PostStatus (New-StatusRepository -Skipped 'it needs a device')
        $result.ExitCode | Should-Be 0 -Because $result.Text
        $result.Text | Should-BeLikeString '*Skipped: Build*'
    }

    It 'posts nothing and says why when <Case>' -ForEach @(
        @{ Case = 'the working tree is not clean'; Change = { Set-RepositoryFile $repository 'new.txt' 'x' }; Message = '*holds uncommitted changes*' }
        @{ Case = 'the commit has no stamp'; Change = { Add-RepositoryCommit $repository @('docs/b.md') }; Message = '*has not passed on commit*' }
        @{ Case = 'HEAD is detached'; Change = { git -C $repository checkout --quiet --detach }; Message = '*HEAD is detached*' }
        @{
            Case = 'origin cannot be fetched'
            Change = { git -C $repository remote set-url origin (Join-Path $TestDrive 'gone.git') }
            Message = '*git fetch failed*'
        }
    ) {
        $repository = New-StatusRepository
        . $Change
        $result = Invoke-PostStatus $repository
        $result.ExitCode | Should-Be 1
        $result.Text | Should-BeLikeString "No status posted: $Message"
        Should-NotInvoke Invoke-Gh -ModuleName LocalCheckStatus
    }

    It 'posts nothing when the skip of a step was not allowed, because the run left no stamp' {
        $repository = New-StatusRepository
        Add-RepositoryCommit $repository @('src/b.cs')
        $row = [pscustomobject]@{ Step = 'Build'; Status = 'SKIP'; MaySkip = '' }
        Write-TestStamp $repository @('build') $row
        (Invoke-PostStatus $repository).ExitCode | Should-Be 1
        Should-NotInvoke Invoke-Gh -ModuleName LocalCheckStatus
    }

    It 'posts nothing when the pull request <Case>' -ForEach @(
        @{ Case = 'has another head'; PullRequest = @{ Head = '1234567890abcdef1234567890abcdef12345678' }; Message = '*the head of pull request 7 is 1234567890ab, not*' }
        @{ Case = 'targets another branch than the run compared with'; PullRequest = @{ BaseRef = 'release' }; Message = '*compared the change with origin/main, but pull request 7 targets release*-Base release.' }
        @{ Case = 'has a text that a check refuses'; PullRequest = @{ Title = 'bad' }; Message = '*Test-Attribution.ps1 failed (exit code 1)*the title is bad*' }
    ) {
        $result = Invoke-PostStatus (New-StatusRepository) $PullRequest
        $result.ExitCode | Should-Be 1
        $result.Text | Should-BeLikeString $Message
        Should-NotInvoke Invoke-Gh -ModuleName LocalCheckStatus
    }

    It 'posts nothing when the run does not cover the change against the base of the pull request' {
        $result = Invoke-PostStatus (New-StatusRepository -Part 'docs')
        $result.ExitCode | Should-Be 1
        $result.Text | Should-BeLikeString '*does not cover the change. Missing: parts build*with -Base main.'
    }

    It 'posts nothing without gh and without a repository on GitHub' {
        $repository = New-StatusRepository
        Mock -ModuleName LocalCheckStatus Find-Gh { $null }
        (Invoke-PostStatus $repository).Text | Should-BeLikeString '*gh is not installed*'
        Mock -ModuleName LocalCheckStatus Get-OriginRepository { '' }
        (Invoke-PostStatus $repository).Text | Should-BeLikeString '*origin is no repository on GitHub*'
    }

    It 'posts nothing and says why when gh <Case>' -ForEach @(
        @{
            Case = 'fails'
            Answer = { [pscustomobject]@{ ExitCode = 4; Output = ''; Error = 'not logged in' } }
            Message = '*gh api failed (exit code 4): not logged in'
        }
        @{
            Case = 'gives no JSON'
            Answer = { [pscustomobject]@{ ExitCode = 0; Output = '{ cut'; Error = '' } }
            Message = '*JSON*'
        }
        @{
            Case = 'cannot be started'
            Answer = { throw [System.ComponentModel.Win32Exception]::new('no such program') }
            Message = '*no such program'
        }
    ) {
        $repository = New-StatusRepository
        Mock -ModuleName LocalCheckStatus Invoke-Gh $Answer
        $saved = $env:LOCAL_CHECK_ROOT
        $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive 'storage'
        try
        {
            $output = @(Invoke-LocalCheckPostStatus -Definition (New-TestDefinition) -Root $repository 6>&1)
        }
        finally
        {
            $env:LOCAL_CHECK_ROOT = $saved
        }

        $output[-1] | Should-Be 1
        "$($output[0])" | Should-BeLikeString "No status posted: $Message"
    }

    It 'fails when GitHub refuses the status' {
        Mock -ModuleName LocalCheckStatus Invoke-Gh { [pscustomobject]@{ ExitCode = 1; Output = ''; Error = 'HTTP 403' } }
        $result = Invoke-PostStatus (New-StatusRepository)
        $result.ExitCode | Should-Be 1
        $result.Text | Should-BeLikeString '*gh api failed (exit code 1): HTTP 403'
    }
}
