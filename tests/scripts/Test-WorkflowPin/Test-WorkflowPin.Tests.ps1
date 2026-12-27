#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    $script:Command = Join-Path $script:Scripts 'Test-WorkflowPin.ps1'
}

Describe 'Test-WorkflowPin.ps1' {
    It 'passes without a pin and needs no answer of GitHub' {
        $result = Invoke-ChildScript $Command @('-Path', (New-Repository 'pins'))
        $result.ExitCode | Should-Be 0
        $result.Line | Should-ContainCollection 'Workflow pins passed: 0 pins.'
    }

    It 'ends with 1 on a finding, such as an exception that no pin needs' {
        $repository = New-Repository 'pins' @{
            'scripts/checks.json' = '{ "workflowPins": { "advisories": [{ "address": "https://github.com/advisories/GHSA-aaaa-bbbb-cccc", "reason": "a", "date": "2026-12-25" }] } }'
        }
        $result = Invoke-ChildScript $Command @('-Path', $repository)
        $result.ExitCode | Should-Be 1
        $result.Line | Should-ContainCollection 'Workflow pins failed: 1 findings in 0 pins.'
    }

    It 'ends with 2 when it cannot run' {
        $repository = New-Repository 'pins' @{ 'scripts/checks.json' = '{' }
        (Invoke-ChildScript $Command @('-Path', $repository)).ExitCode | Should-Be 2
    }
}
