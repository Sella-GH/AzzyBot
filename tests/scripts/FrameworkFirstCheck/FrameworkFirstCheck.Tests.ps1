#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'FrameworkFirstCheck'
    $script:Script = Join-Path $script:Scripts 'Test-FrameworkFirst.ps1'

    function script:Test-Valid
    {
        [CmdletBinding()]
        [OutputType([bool])]
        param([string]$Text)

        return @(Find-FrameworkFirstLine -Body $Text | Where-Object Ok).Count -gt 0
    }

    function script:Get-Problem
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Text)

        return Find-FrameworkFirstLine -Body $Text | ForEach-Object Problem
    }

    # A repository with a base commit and a branch of one commit that changes the file, and the base
    function script:New-ChangeRepository
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$ChangedFile)

        $repository = New-Repository 'framework-first'
        $base = git -C $repository rev-parse HEAD
        Add-RepositoryCommit $repository @($ChangedFile)
        return [pscustomobject]@{ Path = $repository; Base = $base }
    }

    # The check on the command line in the repository, with the variables of the pull request empty unless given
    function script:Invoke-Cli
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Repository, [string[]]$Argument, [hashtable]$Environment = @{})

        $variables = @{ PR_BODY = ''; PR_AUTHOR = '' }
        foreach ($key in $Environment.Keys)
        {
            $variables[$key] = $Environment[$key]
        }
        Push-Location $Repository
        try
        {
            return Invoke-FrameworkFirstCheck -ArgumentList $Argument -Environment $variables
        }
        finally
        {
            Pop-Location
        }
    }
}

Describe 'Find-FrameworkFirstLine' {
    It 'accepts "checked" with what was checked, the search of the repository and why none fits: <Text>' -ForEach @(
        @{ Text = 'Framework first: checked Microsoft.Extensions.Http.Resilience and the repository - neither has hedging' }
        @{ Text = 'Framework first: checked the BCL, framework first: the repository has JsonHelper - used it' }
        @{ Text = "Framework first: checked System.Text.Json converters $([char]0x2013) searched the repository, none fits" }
    ) {
        Test-Valid $Text | Should-BeTrue
    }

    It 'refuses the form "checked" without the search of the repository: <Text>' -ForEach @(
        @{ Text = 'Framework first: checked Polly - it retries' }
        @{ Text = 'Framework first: checked System.Text.Json - it has converters' }
    ) {
        Get-Problem $Text | Should-BeCollection @('no repository search')
    }

    It 'accepts the form "none needed" with the separator <Separator>' -ForEach @(
        @{ Separator = [string][char]0x2013 }
        @{ Separator = [string][char]0x2014 }
        @{ Separator = '-' }
        @{ Separator = ':' }
    ) {
        Test-Valid "Framework first: none needed $Separator the change adds a test for existing code" | Should-BeTrue
    }

    It 'matches the label and the keywords in any letter case, with a list marker: <Text> is <Expected>' -ForEach @(
        @{ Text = 'FRAMEWORK FIRST: NONE NEEDED - a rename'; Expected = $true }
        @{ Text = 'framework first:checked Foo, repository searched - bar'; Expected = $true }
        @{ Text = '- Framework first: none needed - a rename'; Expected = $true }
        @{ Text = 'See Framework first: none needed - a rename'; Expected = $false }
        @{ Text = '**Framework first**: none needed - a rename'; Expected = $false }
    ) {
        Test-Valid $Text | Should-Be $Expected
    }

    It 'finds no line in <Name>' -ForEach @(
        @{ Name = 'an empty text'; Text = '' }
        @{ Name = 'no text'; Text = $null }
        @{ Name = 'another label'; Text = 'Documentation: none needed - a rename' }
        @{ Name = 'fenced code'; Text = (@('```', 'Framework first: none needed - a rename', '```') -join "`n") }
        @{ Name = 'a comment'; Text = '<!-- Framework first: none needed - a rename -->' }
    ) {
        Find-FrameworkFirstLine -Body $Text | Should-BeCollection @()
    }

    It 'finds <Problem> in <Text>' -ForEach @(
        @{ Text = 'Framework first:'; Problem = 'neither form' }
        @{ Text = 'Framework first: checked'; Problem = 'no text' }
        @{ Text = 'Framework first: none needed -'; Problem = 'no text' }
        @{ Text = 'Framework first: none needed - <reason>'; Problem = 'placeholder' }
        @{ Text = 'Framework first: none needed - TBD'; Problem = 'placeholder' }
        @{ Text = 'Framework first: checked <what> - <why>'; Problem = 'placeholder' }
        @{ Text = 'Framework first: checked the repository - <why>'; Problem = 'placeholder' }
        @{ Text = 'Framework first: checked <what> - the repository has none'; Problem = 'placeholder' }
        @{ Text = 'Framework first: checked repository'; Problem = 'no reason' }
        @{ Text = 'Framework first: checked repository -'; Problem = 'no reason' }
        @{ Text = "Framework first: checked the repository $([char]0x2013) "; Problem = 'no reason' }
        @{ Text = 'Framework first: checked the repository-wide helpers'; Problem = 'no reason' }
        @{ Text = 'Framework first: maybe'; Problem = 'neither form' }
    ) {
        Get-Problem $Text | Should-BeCollection @($Problem)
    }
}

Describe 'Find-FrameworkFirstProblem' {
    It 'is content with one good line among bad ones' {
        Find-FrameworkFirstProblem -File @('src/a.cs') -Body "Framework first: maybe`nFramework first: none needed - a rename" |
            Should-BeCollection @()
    }

    It 'names at most five files of a text without the line' {
        $findings = @(Find-FrameworkFirstProblem -File @('a1', 'a2', 'a3', 'a4', 'a5', 'a6', 'a7') -Body 'Text')
        $findings.Count | Should-Be 1
        $findings[0].Where | Should-BeString 'pull request text'
        $findings[0].Message | Should-BeLikeString 'the pull request changes code (a1, a2, a3, a4, a5 and 2 more) but its text has no "Framework first:" line. Add one: *'
    }
}

Describe 'Get-FrameworkFirstChangedPath' {
    It 'names both paths of a rename' {
        Get-FrameworkFirstChangedPath -Output "M`0a.cs`0R100`0old.cs`0new.cs`0" | Should-BeCollection @('a.cs', 'new.cs', 'old.cs')
        Get-FrameworkFirstChangedPath -Output '' | Should-BeCollection @()
    }
}

Describe 'Get-FrameworkFirstCodeGlob' {
    It 'counts the code of a repository without a configuration and not its documents' {
        $glob = Get-FrameworkFirstCodeGlob -Root (New-Repository 'default-glob')
        @(
            Select-FrameworkFirstCodeFile -Paths @(
                'src/Example.Library/A.cs', 'tests/X/T.cs', 'tools/G/P.cs', 'samples/S/P.cs', 'scripts/Tool.ps1',
                'tests/X/.editorconfig'
            ) -Globs $glob
        ).Count | Should-Be 6
        Select-FrameworkFirstCodeFile -Paths @(
            'docs/README.md', 'AGENTS.md', '.github/PULL_REQUEST_TEMPLATE.md', '.github/workflows/ci.yml'
        ) -Globs $glob | Should-BeCollection @()
    }

    It 'takes the globs of frameworkFirst.code' {
        $repository = New-Repository 'own-glob'
        Set-RepositoryFile $repository 'scripts/checks.json' '{ "frameworkFirst": { "code": ["app/**", "Directory.Build.props"] } }'
        Get-FrameworkFirstCodeGlob -Root $repository | Should-BeCollection @('app/**', 'Directory.Build.props')
    }

    It 'throws the error of the tool for the configuration <Content>' -ForEach @(
        @{ Content = '{ "frameworkFirst": ' }
        @{ Content = '{ "frameworkFirst": { "other": [] } }' }
        @{ Content = '{ "frameworkFirst": { "code": "src/**" } }' }
    ) {
        $repository = New-Repository 'bad-glob'
        Set-RepositoryFile $repository 'scripts/checks.json' $Content
        $failure = { Get-FrameworkFirstCodeGlob -Root $repository } | Should-Throw -FullyQualifiedErrorId 'PullRequestCheckToolError'
        $failure.Exception.InnerException | Should-HaveType ([System.IO.InvalidDataException])
    }
}

Describe 'Invoke-FrameworkFirstCheck' {
    It 'refuses a change of code without the line' {
        $repository = New-ChangeRepository 'src/A.cs'
        $result = Invoke-Cli $repository.Path @('--base', $repository.Base) @{ PR_BODY = 'Text' }
        $result.ExitCode | Should-Be 1
        $result.Output -join "`n" | Should-MatchString 'src/A\.cs'
    }

    It 'accepts a change of code with the line, in the text from the variable, a flag or a file' {
        $repository = New-ChangeRepository 'src/A.cs'
        (Invoke-Cli $repository.Path @('--base', $repository.Base) @{
            PR_BODY = 'Framework first: none needed - a rename'
        }).ExitCode | Should-Be 0
        (Invoke-Cli $repository.Path @(
            '--base', $repository.Base, '--body', 'Framework first: checked X and the repository - none fits'
        )).ExitCode | Should-Be 0
        [System.IO.File]::WriteAllText((Join-Path $repository.Path 'body.txt'), "Text`r`nFramework first: none needed - a rename`r`n")
        (Invoke-Cli $repository.Path @('--base', $repository.Base, '--body-file', 'body.txt')).ExitCode | Should-Be 0
    }

    It 'ignores a change of documents only' {
        $repository = New-ChangeRepository 'docs/a.md'
        (Invoke-Cli $repository.Path @('--base', $repository.Base) @{ PR_BODY = '' }).ExitCode | Should-Be 0
    }

    It 'does not check a pull request of dependabot[bot]' {
        $repository = New-ChangeRepository 'src/A.cs'
        (Invoke-Cli $repository.Path @('--base', $repository.Base, '--author', 'dependabot[bot]')).ExitCode |
            Should-Be 0
        (Invoke-Cli $repository.Path @('--base', $repository.Base, '--author', 'example-owner')).ExitCode | Should-Be 1
    }

    It 'judges the change with the globs of the configuration of the repository' {
        $repository = New-ChangeRepository 'app/A.cs'
        (Invoke-Cli $repository.Path @('--base', $repository.Base)).ExitCode | Should-Be 0
        Set-RepositoryFile $repository.Path 'scripts/checks.json' '{ "frameworkFirst": { "code": ["app/**"] } }'
        (Invoke-Cli $repository.Path @('--base', $repository.Base)).ExitCode | Should-Be 1
    }

    It 'exits with 2 when the tool fails' {
        $repository = New-ChangeRepository 'src/A.cs'
        (Invoke-Cli $repository.Path @('--base', 'does-not-exist')).ExitCode | Should-Be 2
        (Invoke-Cli $repository.Path @('--config', 'x.json', '--base', 'HEAD~1')).ExitCode | Should-Be 2
        Set-RepositoryFile $repository.Path 'scripts/checks.json' 'no json'
        $result = Invoke-Cli $repository.Path @('--base', 'HEAD~1')
        $result.ExitCode | Should-Be 2
        $result.Output[0] | Should-BeLikeString '*scripts/checks.json is not valid JSON*'
    }
}

Describe 'Test-FrameworkFirst.ps1' {
    It 'prints the findings and exits with 1 for a change of code without the line' {
        $repository = New-ChangeRepository 'src/A.cs'
        $run = Invoke-ChildScript $script:Script @(
            '--base', $repository.Base, '--body', 'Text', '--author', 'example-owner'
        ) $repository.Path
        $run.ExitCode | Should-Be 1
        $run.Line[-1] | Should-BeString 'framework-first-check: 1 finding(s).' -CaseSensitive
    }
}
