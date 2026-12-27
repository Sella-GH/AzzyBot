#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
}

Describe 'Test-Conventions.ps1' {
    It 'exits with 0 and says so when nothing is found' {
        $repository = New-Repository 'clean' @{ 'a.cs' = @('// Fine.') }
        $run = Invoke-ChildScript $script:ConventionScript @('-Path', $repository, '-Base', 'main', '-All')
        $run.ExitCode | Should-Be 0
        ($run.Line -join "`n") | Should-MatchString 'passed'
    }

    It 'exits with 1 and prints path:line: rule: message for a finding' {
        $repository = New-Repository 'finding' @{ 'a.cs' = @('throw new Exception("One; two.");') }
        $run = Invoke-ChildScript $script:ConventionScript @('-Path', $repository, '-Base', 'main', '-All')
        $run.ExitCode | Should-Be 1
        $run.Line[0] | Should-MatchString '^a\.cs:1: user-text-semicolon: '
    }

    It 'limits the check to the files of -File' {
        $repository = New-Repository 'file' @{ 'a.cs' = @('// per step 1'); 'b.cs' = @('// per step 1') }
        $run = Invoke-ChildScript $script:ConventionScript @('-Path', $repository, '-Base', 'main', '-All', '-File', 'b.cs')
        $run.ExitCode | Should-Be 1
        $run.Line[0] | Should-MatchString '^b\.cs:1:'
        ($run.Line -join "`n") | Should-NotMatchString '^a\.cs'
    }

    It 'exits with 2 for a base that does not exist' {
        $repository = New-Repository 'usage'
        $run = Invoke-ChildScript $script:ConventionScript @('-Path', $repository, '-Base', 'nowhere')
        $run.ExitCode | Should-Be 2
    }

    It 'exits with 2 for -Staged together with -All' {
        $repository = New-Repository 'conflict'
        $run = Invoke-ChildScript $script:ConventionScript @('-Path', $repository, '-Staged', '-All')
        $run.ExitCode | Should-Be 2
    }
}
