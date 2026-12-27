#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'CommitMessageCheck'

    $script:Script = Join-Path $script:Scripts 'Test-CommitMessage.ps1'

    function script:Get-Page
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Reviewed = '2020-01-01', [string]$Body = 'Text.')

        '---'
        'title: Page'
        'type: guide'
        'summary: A page.'
        'audience: [agent, human]'
        'covers: [src/**]'
        "last_reviewed: $Reviewed"
        'status: current'
        '---'
        ''
        '# Page'
        ''
        $Body
    }

    # A repository with a page that covers src/, where the commit has to hold the documents
    function script:New-CoverageRepository
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Configuration = '{ "documentation": { "commit": true } }')

        return New-Repository 'commit' @{
            'docs/guide.md' = Get-Page
            'src/a.txt' = 'one'
            'scripts/checks.json' = $Configuration
        }
    }

    function script:Set-Staged
    {
        [CmdletBinding()]
        param([string]$Repository, [string]$Path, [string[]]$Content)

        Set-RepositoryFile $Repository $Path $Content
        git -C $Repository add -- $Path 2> $null
    }

    function script:Get-Problem
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Repository, [string[]]$MessageLine = 'Change a file', [switch]$MessageOnly)

        $file = Join-Path $TestDrive 'message.txt'
        Set-Content -LiteralPath $file -Value $MessageLine
        $now = [System.DateTimeOffset]::Parse('2030-01-01T12:00:00Z', [cultureinfo]::InvariantCulture)

        return Get-CommitMessageProblem -Root $Repository -MessageFile $file -MessageOnly:$MessageOnly -Now $now
    }
}

Describe 'Get-CommitMessageText' {
    It 'leaves out the comments and the diff of git commit --verbose' {
        $file = Join-Path $TestDrive 'verbose.txt'
        Set-Content -LiteralPath $file -Value @(
            'Subject', '', 'Text', '# A comment', '# ------------------------ >8 ------------------------',
            '# Do not modify', 'diff --git a/a b/a', ' Co-Authored-By: Claude <noreply@anthropic.com>'
        )
        Get-CommitMessageText -Path $file | Should-BeString "Subject`n`nText"
    }

    It 'reads an empty message' {
        $file = Join-Path $TestDrive 'empty.txt'
        Set-Content -LiteralPath $file -Value '' -NoNewline
        Get-CommitMessageText -Path $file | Should-BeEmptyString
    }
}

Describe 'Get-CommitMessageProblem' {
    It 'refuses an AI attribution, also in a merge' {
        $repository = New-CoverageRepository
        $message = @('Change a file', '', 'Co-Authored-By: Claude <noreply@anthropic.com>')
        Get-Problem $repository $message | Should-BeLikeString 'commit message, line 3: a Co-Authored-By trailer names an AI tool*'
        Get-Problem $repository $message -MessageOnly | Should-BeCollection -Count 1
    }

    It 'wants the document that covers a staged file' {
        $repository = New-CoverageRepository
        Set-Staged $repository 'src/a.txt' 'two'
        $problems = @(Get-Problem $repository)
        $problems.Count | Should-Be 1
        $problems[0] | Should-BeLikeString 'docs/guide.md: covered files changed (src/a.txt)*in the commit message'
    }

    It 'passes <Name>' -ForEach @(
        @{ Name = 'a document with the date of today in the same commit'; Message = 'Change a file'; Page = @('2030-01-01') }
        @{
            Name = 'a message that gives the reason'
            Message = @('Change a file', '', 'Documentation: none needed - the page says nothing about the value')
            Page = $null
        }
    ) {
        $repository = New-CoverageRepository
        Set-Staged $repository 'src/a.txt' 'two'
        if ($Page)
        {
            Set-Staged $repository 'docs/guide.md' (Get-Page @Page)
        }
        Get-Problem $repository $Message | Should-BeCollection @()
    }

    It 'reads a relative repository and message file from the current location' {
        $repository = New-CoverageRepository
        Set-Staged $repository 'src/a.txt' 'two'
        Set-Content -LiteralPath (Join-Path $repository 'message.txt') -Value 'Change a file'
        $now = [System.DateTimeOffset]::Parse('2030-01-01T12:00:00Z', [cultureinfo]::InvariantCulture)
        Push-Location -LiteralPath $repository
        try
        {
            $problems = @(Get-CommitMessageProblem -Root '.' -MessageFile 'message.txt' -Now $now)
        }
        finally
        {
            Pop-Location
        }
        $problems.Count | Should-Be 1
        $problems[0] | Should-BeLikeString 'docs/guide.md: covered files changed (src/a.txt)*'
    }

    It 'reads the index and not the working tree' {
        $repository = New-CoverageRepository
        Set-Staged $repository 'src/a.txt' 'two'
        Set-RepositoryFile $repository 'docs/guide.md' (Get-Page '2030-01-01')
        Get-Problem $repository | Should-BeCollection -Count 1
        git -C $repository reset --quiet
        Set-Staged $repository 'docs/guide.md' (Get-Page '2030-01-01')
        Get-Problem $repository | Should-BeCollection @()
    }

    It 'wants a new review date in a changed document' {
        $repository = New-CoverageRepository
        Set-Staged $repository 'docs/guide.md' (Get-Page -Body 'Other text.')
        Get-Problem $repository | Should-BeLikeString 'docs/guide.md: the document changed but last_reviewed is still 2020-01-01*in the commit message'
    }

    It 'checks no document <When>' -ForEach @(
        @{ When = 'in a merge'; Configuration = '{ "documentation": { "commit": true } }'; MessageOnly = $true }
        @{ When = 'where the configuration does not ask for it'; Configuration = '{}'; MessageOnly = $false }
    ) {
        $repository = New-CoverageRepository $Configuration
        Set-Staged $repository 'src/a.txt' 'two'
        Get-Problem $repository -MessageOnly:$MessageOnly | Should-BeCollection @()
    }

    It 'passes the first commit of a repository and leaves branches and index as they are' {
        $repository = Join-Path $TestDrive 'first'
        $null = New-Item -ItemType Directory -Path $repository
        git -C $repository init --quiet
        # test-graph: allow-data - the configuration of the test repository
        Set-Staged $repository 'scripts/checks.json' '{ "documentation": { "commit": true } }'
        Get-Problem $repository | Should-BeCollection @()

        $other = New-CoverageRepository
        Set-Staged $other 'src/a.txt' 'two'
        $before = git -C $other for-each-ref
        $null = Get-Problem $other
        git -C $other for-each-ref | Should-BeString $before
        git -C $other diff --cached --name-only | Should-BeString 'src/a.txt'
    }
}

Describe 'Test-CommitMessage.ps1' {
    It 'exits with <Code> for <Name>' -ForEach @(
        @{ Name = 'a clean message'; Message = 'Change a file'; Configuration = '{}'; Code = 0 }
        @{
            Name = 'an attribution'
            Message = 'Co-Authored-By: Claude <noreply@anthropic.com>'
            Configuration = '{}'
            Code = 1
        }
        @{
            Name = 'a configuration that cannot be used'
            Message = 'Change a file'
            Configuration = '{ "documentation": { "commit": "yes" } }'
            Code = 2
        }
    ) {
        $repository = New-CoverageRepository $Configuration
        $file = Join-Path $TestDrive 'script.txt'
        Set-Content -LiteralPath $file -Value $Message
        $null = pwsh -NoProfile -NonInteractive -File $script:Script -MessageFile $file -Path $repository 2>&1
        $LASTEXITCODE | Should-Be $Code
    }
}
