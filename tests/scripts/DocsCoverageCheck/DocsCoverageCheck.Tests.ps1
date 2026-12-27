#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'DocsCoverageCheck', 'PullRequestCheck'

    $script:Script = Join-Path $script:Scripts 'Test-DocumentationCoverage.ps1'
    $script:Old = '1' * 40
    $script:New = '2' * 40

    function script:Get-Page
    {
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [string]$Covers = '[src/**]',
            [string]$Reviewed = '2020-01-01',
            [string]$Body = 'Text.',
            [string]$Type = 'guide'
        )

        '---'
        'title: Page'
        "type: $Type"
        'summary: A page.'
        'audience: [agent, human]'
        "covers: $Covers"
        "last_reviewed: $Reviewed"
        'status: current'
        '---'
        ''
        '# Page'
        ''
        $Body
    }

    # A repository whose main holds a covering page and the files that it covers, on a branch
    function script:New-CoverageRepository
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([hashtable]$File = @{})

        $files = @{ 'docs/guide.md' = Get-Page; 'src/a.txt' = 'one' }
        foreach ($key in $File.Keys)
        {
            $files[$key] = $File[$key]
        }
        $repository = New-Repository 'coverage' $files
        git -C $repository switch --quiet --create work

        return $repository
    }

    # The findings as "where: message" of a committed range, or of the working tree when Head is empty
    function script:Get-CoverageFinding
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Repository, [string]$Body = '', [string]$Head = 'HEAD', [string]$Now = '2030-01-01T12:00:00Z')

        $list = @('--base', 'main', '--body', $Body, '--root', $Repository)
        if ($Head)
        {
            $list += @('--head', $Head)
        }
        $argument = Read-PullRequestCheckArgument -ArgumentList $list -Environment @{}
        $instant = [System.DateTimeOffset]::Parse($Now, [cultureinfo]::InvariantCulture)

        return Get-DocumentationCoverageFinding -CheckArgument $argument -Now $instant | ForEach-Object { "$($_.Where): $($_.Message)" }
    }
}

Describe 'a document with a long list of paths' {
    It 'needs a review when only the last of its globs matches' {
        $list = "[$((@(1..60 | ForEach-Object { "other/area-$_/**" }) + 'src/**') -join ', ')]"
        $list.Length | Should-BeGreaterThan 400
        $repository = New-CoverageRepository @{ 'docs/guide.md' = Get-Page $list }
        Add-RepositoryCommit $repository @('src/a.txt')
        Get-CoverageFinding $repository | Should-BeLikeString 'docs/guide.md: covered files changed (src/a.txt).*'
    }
}

Describe 'a document that covers a changed file' {
    BeforeAll {
        $script:Repository = New-CoverageRepository
        Add-RepositoryCommit $script:Repository @('src/a.txt')
    }

    It 'needs a review' {
        Get-CoverageFinding $script:Repository | Should-BeString 'docs/guide.md: covered files changed (src/a.txt). Review this document and update last_reviewed, or write "Documentation: none needed - <reason>" in the pull request'
    }

    It 'passes with <Line>' -ForEach @(
        @{ Line = 'Documentation: none needed - only a test changed' }
        @{ Line = 'documentation: NONE NEEDED: only a test changed' }
        @{ Line = '- Documentation: none needed - only a test changed' }
        @{ Line = "Documentation: none needed $([char]0x2013) only a test changed" }
        @{ Line = "Documentation: none needed $([char]0x2014) only a test changed" }
    ) {
        Get-CoverageFinding $script:Repository "Summary.`n`n$Line" | Should-BeCollection @()
    }

    It 'does not pass with <Line>' -ForEach @(
        @{ Line = 'Documentation: none needed' }
        @{ Line = 'Documentation: none needed - <reason>' }
        @{ Line = 'Documentation: none needed - TODO' }
        @{ Line = "Documentation: none needed $([char]0x2013)" }
        @{ Line = "Documentation: none needed $([char]0x2013) <reason>" }
        @{ Line = 'Documentation: not reviewed - moved only' }
        @{ Line = "``````n" + "Documentation: none needed - fenced`n``````" }
        @{ Line = '<!-- Documentation: none needed - commented -->' }
    ) {
        @(Get-CoverageFinding $script:Repository $Line) | Should-BeCollection -Count 1
    }

    It 'passes when the document was reviewed on <Name>' -ForEach @(
        @{ Name = 'the UTC date'; Reviewed = '2030-01-01' }
        @{ Name = 'the date of a clock ahead of UTC'; Reviewed = '2030-01-02' }
    ) {
        $repository = New-CoverageRepository @{ 'docs/guide.md' = Get-Page '[src/**]' $Reviewed }
        Add-RepositoryCommit $repository @('src/a.txt')
        Get-CoverageFinding $repository | Should-BeCollection @()
    }

    It 'names at most five files' {
        $repository = New-CoverageRepository
        Add-RepositoryCommit $repository (1..7 | ForEach-Object { "src/$_.txt" })
        Get-CoverageFinding $repository | Should-BeLikeString '*(src/1.txt, src/2.txt, src/3.txt, src/4.txt, src/5.txt and 2 more)*'
    }

    It 'matches dot segments' {
        $repository = New-CoverageRepository @{ 'docs/guide.md' = Get-Page '[.github/**]' }
        Add-RepositoryCommit $repository @('.github/x.yml')
        @(Get-CoverageFinding $repository) | Should-BeCollection -Count 1
    }

    It 'is skipped when the configuration excludes it' {
        $repository = New-CoverageRepository @{ 'scripts/checks.json' = '{ "documentation": { "exclude": ["docs/guide.md"] } }' }
        Add-RepositoryCommit $repository @('src/a.txt')
        Get-CoverageFinding $repository | Should-BeCollection @()
    }

    It 'needs a review in a further folder of the configuration, and in no other one' {
        $repository = New-CoverageRepository @{
            'scripts/checks.json' = '{ "documentation": { "exclude": ["docs/guide.md"], "folders": ["guides"] } }'
            'guides/a.md' = Get-Page
            'other/a.md' = Get-Page
        }
        Add-RepositoryCommit $repository @('src/a.txt')
        @(Get-CoverageFinding $repository) | Should-BeLikeString 'guides/a.md: covered files changed (src/a.txt).*'
    }

    It 'needs a review when it was only renamed' {
        $repository = New-CoverageRepository
        git -C $repository mv docs/guide.md docs/renamed.md
        Set-RepositoryFile $repository 'src/a.txt' 'changed'
        git -C $repository commit --quiet --all --message move
        Get-CoverageFinding $repository | Should-BeLikeString 'docs/renamed.md: covered files changed (src/a.txt).*'
    }

    It 'counts the old path of a file that a rename moved out of the covered paths' {
        $repository = New-CoverageRepository
        git -C $repository mv src/a.txt other.txt
        git -C $repository commit --quiet --message move
        Get-CoverageFinding $repository | Should-BeLikeString '*(src/a.txt)*'
    }
}

Describe 'the working tree' {
    It 'counts <Name> changes without --head' -ForEach @(
        @{ Name = 'staged'; Path = 'src/a.txt'; Stage = $true }
        @{ Name = 'unstaged'; Path = 'src/a.txt'; Stage = $false }
        @{ Name = 'untracked'; Path = 'src/new.txt'; Stage = $false }
    ) {
        $repository = New-CoverageRepository
        Set-RepositoryFile $repository $Path 'changed'
        if ($Stage)
        {
            git -C $repository add --all
        }
        @(Get-CoverageFinding $repository -Head '') | Should-BeCollection -Count 1
        Get-CoverageFinding $repository | Should-BeCollection @()
    }
}

Describe 'a base that moved on' {
    It 'does not count what it gained, with and without --head' {
        $repository = New-CoverageRepository
        git -C $repository switch --quiet main
        Add-RepositoryCommit $repository @('src/upstream.txt')
        git -C $repository switch --quiet work
        Get-CoverageFinding $repository | Should-BeCollection @()
        Get-CoverageFinding $repository -Head '' | Should-BeCollection @()
    }

    It 'does not count a review that it gained as one of the pull request, in the merge of both' {
        $repository = New-CoverageRepository
        Set-RepositoryFile $repository 'docs/guide.md' (Get-Page -Body 'Changed.')
        git -C $repository commit --quiet --all --message change
        git -C $repository switch --quiet main
        Set-RepositoryFile $repository 'docs/guide.md' (Get-Page -Reviewed '2021-01-01')
        Set-RepositoryFile $repository 'docs/upstream.md' (Get-Page)
        git -C $repository add --all
        git -C $repository commit --quiet --message review
        git -C $repository switch --quiet --detach
        git -C $repository merge --quiet --no-edit work
        Get-CoverageFinding $repository -Head 'work' | Should-BeLikeString 'docs/guide.md: the document changed but last_reviewed is still 2020-01-01.*'
    }

    It 'still checks a document that it renamed, in the merge of both' {
        $repository = New-CoverageRepository
        Set-RepositoryFile $repository 'docs/guide.md' (Get-Page -Body 'Changed.')
        git -C $repository commit --quiet --all --message change
        git -C $repository switch --quiet main
        git -C $repository mv docs/guide.md docs/renamed.md
        git -C $repository commit --quiet --message rename
        git -C $repository switch --quiet --detach
        git -C $repository merge --quiet --no-edit work
        Get-CoverageFinding $repository -Head 'work' | Should-BeLikeString 'docs/guide.md: the document changed but last_reviewed is still 2020-01-01.*'
    }
}

Describe 'a document that git does not track' {
    It 'is no part of the pull request that --head names' {
        $repository = New-CoverageRepository
        Set-RepositoryFile $repository 'src/a.txt' 'changed'
        git -C $repository commit --quiet --all --message change
        $before = @(Get-CoverageFinding $repository -Head 'work')
        Copy-Item -LiteralPath (Join-Path $repository 'docs/guide.md') -Destination (Join-Path $repository 'docs/draft.md')
        @(Get-CoverageFinding $repository -Head 'work') | Should-BeCollection $before
    }
}

Describe 'a changed document' {
    It 'needs a new last_reviewed' {
        $repository = New-CoverageRepository
        Set-RepositoryFile $repository 'docs/guide.md' (Get-Page -Body 'Changed.')
        git -C $repository commit --quiet --all --message change
        Get-CoverageFinding $repository | Should-BeString 'docs/guide.md: the document changed but last_reviewed is still 2020-01-01. Update it after checking the document against the code, or write "Documentation: not reviewed - <reason>" in the pull request'
        Get-CoverageFinding $repository 'Documentation: not reviewed - rewrapped' | Should-BeCollection @()
        Get-CoverageFinding $repository 'Documentation: none needed - rewrapped' | Should-BeCollection @()
        Get-CoverageFinding $repository -Now '2020-01-01T12:00:00Z' | Should-BeCollection @()
    }

    It 'passes with a new date' {
        $repository = New-CoverageRepository
        Set-RepositoryFile $repository 'docs/guide.md' (Get-Page -Reviewed '2021-01-01' -Body 'Changed.')
        Set-RepositoryFile $repository 'src/a.txt' 'changed'
        git -C $repository commit --quiet --all --message change
        Get-CoverageFinding $repository | Should-BeCollection @()
    }

    It 'needs a new last_reviewed when it was renamed too, and passes when it was only renamed' {
        $repository = New-CoverageRepository
        git -C $repository mv docs/guide.md docs/renamed.md
        git -C $repository commit --quiet --message rename
        Get-CoverageFinding $repository | Should-BeCollection @()
        Set-RepositoryFile $repository 'docs/renamed.md' (Get-Page -Body 'Changed.')
        git -C $repository commit --quiet --all --message change
        Get-CoverageFinding $repository | Should-BeLikeString 'docs/renamed.md: the document changed but last_reviewed is still 2020-01-01.*'
        Get-CoverageFinding $repository 'Documentation: not reviewed - renamed' | Should-BeCollection @()
    }

    It 'passes when it is new' {
        $repository = New-CoverageRepository
        Set-RepositoryFile $repository 'docs/new.md' (Get-Page '[]')
        git -C $repository add --all
        git -C $repository commit --quiet --message new
        Get-CoverageFinding $repository | Should-BeCollection @()
    }

    It 'passes for the type <Type>' -ForEach @(@{ Type = 'index' }, @{ Type = 'history' }) {
        $repository = New-CoverageRepository @{ 'docs/guide.md' = Get-Page -Type $Type }
        Set-RepositoryFile $repository 'docs/guide.md' (Get-Page -Type $Type -Body 'Changed.')
        git -C $repository commit --quiet --all --message change
        Get-CoverageFinding $repository | Should-BeCollection @()
    }
}

Describe 'action pins' {
    BeforeAll {
        function script:Get-Workflow
        {
            [CmdletBinding()]
            [OutputType([string])]
            param([string]$Commit, [string]$Tag, [string]$Run = 'x')

            'jobs:'
            '  a:'
            '    steps:'
            "      - uses: owner/action@$Commit # $Tag"
            "      - run: $Run"
        }
    }

    It 'do not count as a change of a covered file' {
        $repository = New-CoverageRepository @{
            'docs/guide.md' = Get-Page '[.github/**]'
            '.github/workflows/ci.yml' = Get-Workflow $script:Old 'v1'
        }
        Set-RepositoryFile $repository '.github/workflows/ci.yml' (Get-Workflow $script:New 'v2')
        git -C $repository commit --quiet --all --message pins
        Get-CoverageFinding $repository | Should-BeCollection @()
        Get-CoverageFinding $repository -Head '' | Should-BeCollection @()
    }

    It 'do not hide another change of the same file' {
        $repository = New-CoverageRepository @{
            'docs/guide.md' = Get-Page '[.github/**]'
            '.github/workflows/ci.yml' = Get-Workflow $script:Old 'v1'
        }
        Set-RepositoryFile $repository '.github/workflows/ci.yml' (Get-Workflow $script:New 'v2' 'y')
        git -C $repository commit --quiet --all --message change
        @(Get-CoverageFinding $repository) | Should-BeCollection -Count 1
    }

    It 'are only the same action moved to another commit' {
        $hunk = "--- a/x`n+++ b/x`n@@ -1 +1 @@`n-  uses: owner/a@$($script:Old) # v1`n+  uses: owner/b@$($script:New) # v1"
        Test-DocumentationCoveragePinOnly $hunk | Should-BeFalse
        Test-DocumentationCoveragePinOnly ($hunk.Replace('owner/b', 'owner/a')) | Should-BeTrue
        Test-DocumentationCoveragePinOnly '' | Should-BeFalse
    }
}

Describe 'Get-DocumentationCoverageWaiver' {
    It 'waives the review alone with not reviewed, and everything with none needed' {
        $review = Get-DocumentationCoverageWaiver 'Documentation: not reviewed - moved'
        $review.All | Should-BeFalse
        $review.Review | Should-BeTrue
        (Get-DocumentationCoverageWaiver 'Documentation: none needed - no behaviour').All | Should-BeTrue
    }
}

Describe 'Test-DocumentationCoverageToday' {
    It 'is the UTC date or the date of a clock up to 14 hours ahead' {
        $late = [System.DateTimeOffset]::new(2026, 11, 28, 23, 30, 0, [timespan]::Zero)
        $morning = [System.DateTimeOffset]::new(2026, 11, 28, 9, 59, 0, [timespan]::Zero)
        Test-DocumentationCoverageToday '2026-11-28' $late | Should-BeTrue
        Test-DocumentationCoverageToday '2026-11-29' $late | Should-BeTrue
        Test-DocumentationCoverageToday '2026-11-29' $morning | Should-BeFalse
        Test-DocumentationCoverageToday '2026-11-27' $late | Should-BeFalse
        Test-DocumentationCoverageToday '2026-11-30' $late | Should-BeFalse
        Test-DocumentationCoverageToday '' $late | Should-BeFalse
    }
}

Describe 'Test-DocumentationCoverage.ps1' {
    BeforeAll {
        $script:Repository = New-CoverageRepository
        Add-RepositoryCommit $script:Repository @('src/a.txt')
    }

    It 'exits with 1 and prints the finding' {
        $run = Invoke-ChildScript $script:Script @('--base', 'main', '--head', 'HEAD', '--root', $script:Repository)
        $run.ExitCode | Should-Be 1
        $run.Line[0] | Should-BeLikeString 'documentation-coverage-check: docs/guide.md: covered files changed*'
        $run.Line[1] | Should-BeString 'documentation-coverage-check: 1 finding(s).'
    }

    It 'exits with 0 with --pending and still prints the finding' {
        $run = Invoke-ChildScript $script:Script @('--base', 'main', '--pending', '--root', $script:Repository)
        $run.ExitCode | Should-Be 0
        $run.Line[0] | Should-BeLikeString 'documentation-coverage-check: docs/guide.md:*'
    }

    It 'exits with 2 for a failure of the tool, also with --pending' {
        $run = Invoke-ChildScript $script:Script @('--base', 'nope', '--pending', '--root', $script:Repository)
        $run.ExitCode | Should-Be 2
        ($run.Line -join "`n") | Should-MatchString 'documentation-coverage-check: failed:'
        (Invoke-ChildScript $script:Script @('--bogus')).ExitCode | Should-Be 2
    }

    It 'skips the pull request of dependabot' {
        (Invoke-ChildScript $script:Script @('--author', 'dependabot[bot]', '--root', $script:Repository)).ExitCode |
            Should-Be 0
    }
}
