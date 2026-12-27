#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    $script:SpellingScript = Join-Path $script:Scripts 'Test-BritishSpelling.ps1'
}

Describe 'Test-BritishSpelling.ps1' {
    It 'exits with 0 and says so when nothing is found' {
        $repository = New-Repository 'clean' @{ 'a.md' = @('The colour.') }
        $run = Invoke-ChildScript $script:SpellingScript @('-Path', $repository, '-Base', 'main', '-All')
        $run.ExitCode | Should-Be 0
        ($run.Line -join "`n") | Should-MatchString 'passed'
    }

    It 'exits with 1 and prints path:line: british-spelling: message for a finding' {
        $repository = New-Repository 'finding' @{ 'a.md' = @('The color.') }
        $run = Invoke-ChildScript $script:SpellingScript @('-Path', $repository, '-Base', 'main', '-All')
        $run.ExitCode | Should-Be 1
        $run.Line[0] | Should-BeString "a.md:1: british-spelling: 'color' is American, write 'colour'"
        $run.Line[-1] | Should-BeString 'British spelling check: 1 finding(s) in 2 files.'
    }

    It 'exits with 2 for a base that does not exist' {
        $repository = New-Repository 'usage'
        $run = Invoke-ChildScript $script:SpellingScript @('-Path', $repository, '-Base', 'nowhere')
        $run.ExitCode | Should-Be 2
        ($run.Line -join "`n") | Should-MatchString 'British spelling check failed'
    }

    It 'exits with 2 for a configuration that it cannot use' {
        $repository = New-Repository 'broken' @{ 'scripts/checks.json' = @('{ "spelling": [] }') }
        $run = Invoke-ChildScript $script:SpellingScript @('-Path', $repository, '-All')
        $run.ExitCode | Should-Be 2
    }
}
