#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    $script:Script = Join-Path $script:Scripts 'Test-Shell.ps1'

    $script:Good = @('#!/usr/bin/env bash', 'if true; then', '  printf ''%s\n'' a', 'fi')
    # Indented by four spaces, which shfmt changes to two
    $script:Wide = @('#!/usr/bin/env bash', 'if true; then', '    printf ''%s\n'' a', 'fi')

    function script:Invoke-Check
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Repository, [string[]]$Argument = @())

        return Invoke-ChildScript $script:Script (@('-Path', $Repository) + $Argument)
    }

    function script:Get-Text
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Repository, [string]$Path)

        return [System.IO.File]::ReadAllText((Join-Path $Repository $Path))
    }
}

Describe 'Test-Shell.ps1 without a script to read' {
    It 'passes a repository without a shell script' {
        $run = Invoke-Check (New-Repository 'none')
        $run.ExitCode | Should-Be 0
        $run.Line | Should-BeCollection @('Shell form check passed: no shell script.')
    }

    It 'ends with 2 when the check cannot run' {
        $repository = New-Repository 'broken' @{ 'scripts/checks.json' = '{' }
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 2
        "$($run.Line)" | Should-BeLikeString 'Shell form check could not run: scripts/checks.json is not valid JSON*'
    }
}

Describe 'Test-Shell.ps1' -Tag 'Network' {
    It 'passes the scripts and the hooks, tracked or new, and leaves ignored files out' {
        $repository = New-Repository 'good' @{
            'a.sh' = $Good
            '.githooks/pre-commit' = $Good
            '.gitignore' = 'ignored.sh'
        }
        Set-RepositoryFile $repository 'lib/new.sh' $Good
        Set-RepositoryFile $repository 'ignored.sh' $Wide

        $run = Invoke-Check $repository

        $run.ExitCode | Should-Be 0
        $run.Line | Should-BeCollection @('Shell form check passed: 3 scripts.')
    }

    It 'reports a file that differs with its first changed line and the diff, and leaves it as it is' {
        $repository = New-Repository 'wide' @{ '.githooks/pre-commit' = $Wide }

        $run = Invoke-Check $repository

        $run.ExitCode | Should-Be 1
        $run.Line[0] | Should-BeString '.githooks/pre-commit:3: [format] shfmt formats this file differently. Run scripts/Test-Shell.ps1 -Fix.'
        $run.Line | Should-ContainCollection '+  printf ''%s\n'' a'
        $run.Line[-1] | Should-BeString 'Shell form check failed: 1 findings in 1 of 1 scripts.'
        Get-Text $repository '.githooks/pre-commit' | Should-BeLikeString '*    printf*'
    }

    It 'rewrites such a file with -Fix and passes' {
        $repository = New-Repository 'fix' @{ 'a.sh' = $Wide }

        $run = Invoke-Check $repository '-Fix'

        $run.ExitCode | Should-Be 0
        $run.Line | Should-BeCollection @('a.sh: reformatted', 'Shell form check passed: 1 scripts.')
        Get-Text $repository 'a.sh' | Should-BeString (($Good -join "`n") + "`n") -CaseSensitive
    }

    It 'reads the rules from the corrected file with -Fix' {
        # 121 characters with four spaces in front, and 119 with two
        $line = '    x ' + ('a' * 113) + ' b'
        $repository = New-Repository 'shorter' @{ 'a.sh' = @('if true; then', $line, 'fi') }
        (Invoke-Check $repository).Line | Should-ContainCollection 'Shell form check failed: 2 findings in 1 of 1 scripts.'

        (Invoke-Check $repository '-Fix').ExitCode | Should-Be 0
    }

    It 'fails on a finding of a rule, also with -Fix' {
        $repository = New-Repository 'rule' @{ 'a.sh' = @('#!/usr/bin/env bash', 'echo a') }

        $run = Invoke-Check $repository '-Fix'

        $run.ExitCode | Should-Be 1
        $run.Line[0] | Should-BeLikeString 'a.sh:2: `[avoid-echo`] *'
        $run.Line[-1] | Should-BeString 'Shell form check failed: 1 findings in 1 of 1 scripts.'
    }

    It 'reports a file that does not parse, and reads the others' {
        $repository = New-Repository 'syntax' @{ 'a.sh' = @('if true; then', '  echo a'); 'b.sh' = @('echo b') }

        $run = Invoke-Check $repository

        $run.ExitCode | Should-Be 1
        $run.Line[0] | Should-BeLikeString 'a.sh:1: `[syntax`] *'
        $run.Line[1] | Should-BeLikeString 'b.sh:1: `[avoid-echo`] *'
        $run.Line[-1] | Should-BeString 'Shell form check failed: 2 findings in 2 of 2 scripts.'
    }

    It 'leaves out the files of shell.exclude, for the form and the rules' {
        $repository = New-Repository 'exclude' @{
            '.githooks/post-checkout' = @('if true; then', '    echo a', 'fi')
            'a.sh' = $Good
            'scripts/checks.json' = '{ "shell": { "exclude": [".githooks/post-*"] } }'
        }

        $run = Invoke-Check $repository '-Fix'

        $run.ExitCode | Should-Be 0
        $run.Line | Should-BeCollection @('Shell form check passed: 1 scripts.')
        Get-Text $repository '.githooks/post-checkout' | Should-BeLikeString '*    echo a*'
    }
}
