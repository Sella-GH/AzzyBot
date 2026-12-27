#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'InvokeLocalCheckTestHelpers.ps1')
}

Describe 'A run of Invoke-LocalCheck.ps1' {
    It 'fails with -Strict on a skip that the project allows' {
        $run = Invoke-Check (New-CheckRepository 'SKIP' 'it needs a device') @('-Strict')
        $run.ExitCode | Should-Be 1
        $run.Text | Should-BeLikeString '*Local check FAILED: 1 step(s): Own.*'
    }

    It 'pushes nothing after a failure and removes the stamp of an earlier run' {
        $repository = New-CheckRepository
        (Invoke-Check $repository).ExitCode | Should-Be 0
        @(Get-ChildItem -LiteralPath (Join-Path $repository '.git/local-check') -File) | Should-BeCollection -Count 1
        Set-RepositoryFile $repository 'left.txt' 'x'
        Set-RepositoryFile $repository 'scripts/LocalCheckSteps.psm1' 'function Get-LocalCheckGeneralStep { param($Root) @{ Name = ''Broken''; Action = { throw ''it broke'' } } }'
        $run = Invoke-Check $repository @('-Push')
        $run.ExitCode | Should-Be 1
        @(Get-ChildItem -LiteralPath (Join-Path $repository '.git/local-check') -File) | Should-BeCollection -Count 0
        Test-Pushed $repository | Should-BeFalse
    }

    It 'fails and pushes nothing when an action ends the run with <Name>' -ForEach @(
        @{ Name = 'exit 0'; Action = 'exit 0' }
        @{ Name = 'a break to a label'; Action = 'break outer' }
    ) {
        $repository = New-CheckRepository -Action $Action
        $run = Invoke-Check $repository @('-Push')
        $run.ExitCode | Should-Be 1 -Because $run.Text
        $run.Text | Should-BeLikeString '*Local check FAILED: the last step ended the whole run*'
        Test-Pushed $repository | Should-BeFalse
        @(Get-ChildItem -LiteralPath (Join-Path $repository '.git/local-check') -File) | Should-BeCollection -Count 0
    }
}
