#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PullRequestCheck'
}

Describe 'Read-PullRequestCheckArgument' {
    It 'lets a flag win over its environment variable' {
        $arguments = Read-PullRequestCheckArgument -ArgumentList @('--title', 'T', '--author', 'a') -Environment @{
            PR_TITLE = 'E'
            PR_BODY = 'B'
            PR_AUTHOR = 'e'
        }
        $arguments.Title | Should-BeString 'T' -CaseSensitive
        $arguments.Body | Should-BeString 'B' -CaseSensitive
        $arguments.Author | Should-BeString 'a' -CaseSensitive
    }

    It 'throws the error of the tool for <Name>' -ForEach @(
        @{ Name = 'an unknown flag'; Argument = @('--nope') }
        @{ Name = 'a flag in another letter case'; Argument = @('--TITLE', 'T') }
        @{ Name = 'a flag without a value'; Argument = @('--title') }
        @{ Name = 'a commit that starts with a dash'; Argument = @('--base', '--evil') }
        @{ Name = 'an empty commit'; Argument = @('--head', '') }
    ) {
        { Read-PullRequestCheckArgument -ArgumentList $Argument -Environment @{} } | Should-Throw -FullyQualifiedErrorId 'PullRequestCheckToolError'
    }

    It 'takes a value for an option only where a dash is its first character' {
        { Read-PullRequestCheckArgument -ArgumentList @('--base', '-x') -Environment @{} } |
            Should-Throw -FullyQualifiedErrorId 'PullRequestCheckToolError'
        # A comparison that follows the culture passes over a character without width
        $value = "$([char]0x200B)-x"
        $base = (Read-PullRequestCheckArgument -ArgumentList @('--base', $value) -Environment @{}).Base
        $base.Length | Should-Be 3
        [string]::Equals($base, $value, [System.StringComparison]::Ordinal) | Should-BeTrue
    }

    It 'reads the text of --body-file relative to the location' {
        Set-RepositoryFile $TestDrive 'body.md' @('Line one', 'Line two')
        Push-Location $TestDrive
        try
        {
            (Read-PullRequestCheckArgument -ArgumentList @('--body-file', 'body.md') -Environment @{}).Body |
                Should-BeString "Line one`nLine two`n" -CaseSensitive
        }
        finally
        {
            Pop-Location
        }
    }

    It 'takes the root from PR_CHECK_ROOT, else from the location' {
        (Read-PullRequestCheckArgument -Environment @{ PR_CHECK_ROOT = $TestDrive }).Root | Should-BeString $TestDrive
        Push-Location $TestDrive
        try
        {
            (Read-PullRequestCheckArgument -Environment @{}).Root | Should-BeString $TestDrive
        }
        finally
        {
            Pop-Location
        }
    }
}

Describe 'Test-PullRequestCheckExempt' {
    It 'exempts <Author>' -ForEach @(
        @{ Author = 'dependabot[bot]' }
        @{ Author = ' Dependabot[bot] ' }
    ) {
        Test-PullRequestCheckExempt -Author $Author | Should-BeTrue
    }

    It 'does not exempt <Author>' -ForEach @(
        @{ Author = '' }
        @{ Author = 'example-owner' }
        @{ Author = 'dependabot' }
    ) {
        Test-PullRequestCheckExempt -Author $Author | Should-BeFalse
    }

    It 'exempts a given bot, in any letter case, and still dependabot[bot]' {
        Test-PullRequestCheckExempt -Author ' Sync[bot] ' -Bot 'release[bot]', 'sync[bot]' | Should-BeTrue
        Test-PullRequestCheckExempt -Author 'dependabot[bot]' -Bot 'sync[bot]' | Should-BeTrue
        Test-PullRequestCheckExempt -Author 'sync' -Bot 'sync[bot]' | Should-BeFalse
        Test-PullRequestCheckExempt -Author '' -Bot 'sync[bot]' | Should-BeFalse
    }
}

Describe 'ConvertFrom-PullRequestCheckNameStatus' {
    It 'names both paths of a rename or a copy and one of every other change' {
        $entries = @(ConvertFrom-PullRequestCheckNameStatus -Output "M`0a`0R090`0b`0c`0C100`0d`0e`0D`0f`0")
        $entries.Status | Should-BeCollection 'M', 'R', 'C', 'D'
        $entries.ForEach({ $_.Path -join ' ' }) | Should-BeCollection 'a', 'b c', 'd e', 'f'
    }

    It 'returns nothing for an empty output' {
        ConvertFrom-PullRequestCheckNameStatus -Output '' | Should-BeCollection @()
    }
}

Describe 'Test-PullRequestCheckText' {
    It 'takes <_> for no text' -ForEach '', '  -  ', '<reason>', 'TODO', 'n/a', '(none)', 'What?', '"why"', 'reason.' {
        Test-PullRequestCheckText -Text $_ | Should-BeFalse
    }

    It 'takes <_> for a text' -ForEach 'moved only', 'what the parser does', '<hint> and more' {
        Test-PullRequestCheckText -Text $_ | Should-BeTrue
    }
}

Describe 'Invoke-PullRequestCheckGit' {
    It 'keeps the error of a git that cannot be started as the inner exception' {
        $failure = { Invoke-PullRequestCheckGit -Root (Join-Path $TestDrive 'missing') -ArgumentList 'status' } |
            Should-Throw -FullyQualifiedErrorId 'PullRequestCheckToolError'
        $failure.Exception.InnerException | Should-NotBeNull -ErrorAction Stop
        $failure.Exception.Message |
            Should-BeString "git status failed: $($failure.Exception.InnerException.Message)" -CaseSensitive
    }
}

Describe 'Resolve-PullRequestCheckRange' {
    BeforeAll {
        $script:Repository = New-RepositoryWithOrigin 'range'
        Add-RepositoryCommit $script:Repository @('b.txt')
    }

    It 'takes the head from HEAD and the base from the merge base with origin/main' {
        $range = Resolve-PullRequestCheckRange -CheckArgument ([pscustomobject]@{
                Root = $script:Repository
                Base = $null
                Head = $null
            })
        $range.Head | Should-BeString 'HEAD'
        $range.Base | Should-BeString (git -C $script:Repository rev-parse origin/main)
    }

    It 'throws the error of the tool for a commit that does not exist' {
        {
            Resolve-PullRequestCheckRange -CheckArgument ([pscustomobject]@{
                    Root = $script:Repository
                    Base = 'does-not-exist'
                    Head = $null
                })
        } | Should-Throw -FullyQualifiedErrorId 'PullRequestCheckToolError'
    }

    It 'takes the local main in a repository without a remote' {
        $alone = New-Repository 'alone'
        $range = Resolve-PullRequestCheckRange -CheckArgument ([pscustomobject]@{
                Root = $alone
                Base = $null
                Head = $null
            })
        $range.Base | Should-BeString (git -C $alone rev-parse main)
    }

    It 'throws the error of the tool in a clone with a remote and without origin/main' {
        $incomplete = New-RepositoryWithOrigin 'incomplete'
        git -C $incomplete update-ref -d refs/remotes/origin/main
        $failure = {
            Resolve-PullRequestCheckRange -CheckArgument ([pscustomobject]@{
                    Root = $incomplete
                    Base = $null
                    Head = $null
                })
        } | Should-Throw -ExceptionMessage 'Cannot find the merge base with origin/main. Pass --base. git merge-base origin/main HEAD failed: *'
        $failure.Exception.InnerException.Message | Should-BeLikeString 'git merge-base origin/main HEAD failed: *'
    }

    It 'throws the error of the tool outside a repository' {
        $folder = Join-Path $TestDrive 'no-repository'
        $null = New-Item -ItemType Directory -Path $folder
        {
            Resolve-PullRequestCheckRange -CheckArgument ([pscustomobject]@{ Root = $folder; Base = 'HEAD'; Head = $null })
        } | Should-Throw -FullyQualifiedErrorId 'PullRequestCheckToolError'
    }
}

Describe 'Format-PullRequestCheckQuote' {
    It 'keeps a line of 160 characters and cuts a longer one to 157 and three dots' {
        Format-PullRequestCheckQuote -Text ('a' * 160) | Should-BeString ('a' * 160) -CaseSensitive
        Format-PullRequestCheckQuote -Text ('a' * 161) | Should-BeString (('a' * 157) + '...') -CaseSensitive
    }
}

Describe 'Invoke-PullRequestCheck' {
    It 'reports each finding and the count, with the exit code <Code>' -ForEach @(
        @{ Finding = @(); Code = 0; Expected = @('x: 0 finding(s).') }
        @{ Finding = @([pscustomobject]@{ Where = 'w'; Message = 'm' }); Code = 1; Expected = @('x: w: m', 'x: 1 finding(s).') }
    ) {
        $finding = $Finding
        $result = Invoke-PullRequestCheck -Name 'x' -Environment @{} -ScriptBlock { $finding }.GetNewClosure()
        $result.ExitCode | Should-Be $Code
        $result.Output | Should-BeCollection $Expected
        $result.Error | Should-BeCollection @()
    }

    It 'does not run the check for dependabot[bot]' {
        $list = @('--author', 'dependabot[bot]')
        $result = Invoke-PullRequestCheck -Name 'x' -ArgumentList $list -Environment @{} -ScriptBlock {
            throw 'not run'
        }
        $result.ExitCode | Should-Be 0
        $result.Output | Should-BeCollection @('x: the pull request is by dependabot[bot], nothing to check.', 'x: 0 finding(s).')
    }

    It 'exits with <Code> for <Author> when the configuration exempts bots by check' -ForEach @(
        @{ Author = 'sync[bot]'; Code = 0 }
        @{ Author = 'release[bot]'; Code = 0 }
        @{ Author = 'title[bot]'; Code = 1 }
        @{ Author = 'example-owner'; Code = 1 }
    ) {
        $root = Join-Path $TestDrive 'exempt'
        Set-RepositoryFile $root 'scripts/checks.json' '{ "pullRequest": { "exempt": { "*": ["sync[bot]"], "framework-first-check": ["release[bot]"], "title-length-check": ["title[bot]"] } } }'

        $result = Invoke-PullRequestCheck -Name 'framework-first-check' -ArgumentList @(
            '--root', $root, '--author', $Author
        ) -Environment @{} -ScriptBlock { [pscustomobject]@{ Where = 'w'; Message = 'm' } }

        $result.ExitCode | Should-Be $Code
    }

    It 'fails with the exit code 2 when the configuration cannot be used' {
        $root = Join-Path $TestDrive 'broken'
        Set-RepositoryFile $root 'scripts/checks.json' '{'

        $list = @('--root', $root)
        (Invoke-PullRequestCheck -Name 'x' -ArgumentList $list -Environment @{} -ScriptBlock { @() }).ExitCode |
            Should-Be 2
    }

    It 'fails with the exit code 2 and the message of the tool' {
        $result = Invoke-PullRequestCheck -Name 'x' -ArgumentList @('--nope') -Environment @{} -ScriptBlock { @() }
        $result.ExitCode | Should-Be 2
        $result.Output | Should-BeCollection @('x: failed: Unknown argument: --nope')
        $result.Error | Should-BeCollection @()
    }

    It 'leaves the stack trace of an unexpected error for the standard error' {
        $result = Invoke-PullRequestCheck -Name 'x' -Environment @{} -ScriptBlock { throw 'boom' }
        $result.ExitCode | Should-Be 2
        $result.Output | Should-BeCollection @('x: failed: boom')
        @($result.Error).Count | Should-BeGreaterThan 0
    }
}
