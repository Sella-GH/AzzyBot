#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../WorkflowTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowForm'
}

# The rules pin and credentials have their tests in those of LocalCheckWorkflowForm
Describe 'The rules of uses:' {
    Context 'own' {
        It 'refuses ./ in a step, a job and an action' {
            Get-FormProblem (New-FormWorkflow -Step '      - uses: ./.github/actions/build') |
                Should-BeLikeString '11: own: ./.github/actions/build * Write $/.github/actions/build' -CaseSensitive
            $job = 'name: A', 'on: workflow_call', 'permissions: {}', 'jobs:', '  call:', '    name: Call', '    uses: ''./.github/workflows/b.yml'''
            Get-FormProblem $job | Should-BeLikeString '7: own: *'
            Get-FormProblem (New-FormAction '    - uses: ./.github/actions/b') -Path '.github/actions/a/action.yml' |
                Should-BeLikeString '5: own: *'
        }

        It 'passes $/ without a pin' {
            Get-FormProblem (New-FormWorkflow -Step '      - uses: $/.github/actions/build') | Should-BeCollection @()
        }

        It 'takes a waiver' {
            $step = '      # workflow-form: allow-own - the step before writes the action', '      - uses: ./out'
            Get-FormProblem (New-FormWorkflow -Step $step) | Should-BeCollection @()
        }
    }

    Context 'a uses: that cannot be read' {
        It 'refuses <Case>' -ForEach @(
            @{ Case = 'a block'; Lines = @('      - uses: >-', '          owner/name@v1') }
            @{ Case = 'an alias with further words'; Lines = @('      - uses: owner name') }
        ) {
            Get-FormProblem (New-FormWorkflow -Step $Lines) | Should-BeLikeString '11: form: *'
        }

        It 'reads no uses: in the text of a script' {
            Get-FormProblem (New-FormWorkflow -Step '      - run: |', '          uses: owner/name@v1', '          secrets: inherit') |
                Should-BeCollection @()
        }
    }
}
