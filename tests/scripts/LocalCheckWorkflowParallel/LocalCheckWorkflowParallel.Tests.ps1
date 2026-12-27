#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../WorkflowTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowForm'

    # Two steps in the background with the ids a and b in the lines 11 to 16, and the given steps from line 17
    function script:New-Background
    {
        [CmdletBinding()]
        [OutputType([string[]])]
        param([string[]]$Step)

        return New-FormWorkflow -Step (@(
                '      - id: a', '        run: a', '        background: true',
                '      - id: b', '        run: b', '        background: true') + $Step)
    }
}

Describe 'The rule parallel' {
    It 'passes <Case>' -ForEach @(
        @{ Case = 'a wait for one'; Step = @('      - wait: a') }
        @{ Case = 'a wait for several'; Step = @('      - wait: [a, b]') }
        @{ Case = 'a cancel'; Step = @('      - cancel: b') }
        @{ Case = 'a wait for all'; Step = @('      - wait-all:', '      - wait-all: true') }
        @{ Case = 'a wait for several, one on each line'; Step = @('      - wait:', '          - a', '          - b') }
        @{ Case = 'a group of steps'; Step = @('      - parallel:', '          - name: C', '            if: failure()', '            run: c', '          - run: d') }
        @{ Case = 'a wait in a group for a step before it'; Step = @('      - parallel:', '          - run: c', '          - wait: a') }
        @{ Case = 'a step that does not run in the background'; Step = @('      - run: c', '        background: false') }
    ) {
        Get-FormProblem (New-Background $Step) | Should-BeCollection @()
    }

    It 'refuses <Case>' -ForEach @(
        @{ Case = 'another value of background'; Step = @('      - run: c', '        background: yes'); Line = 18 }
        @{ Case = 'a wait for no step'; Step = @('      - wait: c'); Line = 17 }
        @{ Case = 'a list with one unknown id'; Step = @('      - wait: [a, c]'); Line = 17 }
        @{ Case = 'an empty wait'; Step = @('      - wait: []'); Line = 17 }
        @{ Case = 'a cancel of no step'; Step = @('      - cancel: c'); Line = 17 }
        @{ Case = 'a cancel of several'; Step = @('      - cancel: [a, b]'); Line = 17 }
        @{ Case = 'another value of wait-all'; Step = @('      - wait-all: false'); Line = 17 }
        @{ Case = 'a wait for a later step'; Step = @('      - wait: c', '      - id: c', '        run: c', '        background: true'); Line = 17 }
        @{ Case = 'a wait for a step in the foreground'; Step = @('      - id: c', '        run: c', '      - wait: c'); Line = 19 }
        @{ Case = 'a condition at a wait'; Step = @('      - wait: a', '        if: failure()'); Line = 18 }
        @{ Case = 'a condition at a wait for all'; Step = @('      - if: failure()', '        wait-all:'); Line = 17 }
        @{ Case = 'a condition at a cancel'; Step = @('      - cancel: a', '        if: failure()'); Line = 18 }
        @{ Case = 'a group with a name'; Step = @('      - name: All', '        parallel:', '          - run: c'); Line = 18 }
        @{ Case = 'a group without steps'; Step = @('      - parallel:'); Line = 17 }
        @{ Case = 'a wait for no step in a group'; Step = @('      - parallel:', '          - run: c', '          - wait: c'); Line = 19 }
    ) {
        Get-FormProblem (New-Background $Step) | Should-BeLikeString "${Line}: parallel: *"
    }

    It 'looks only at the steps of the same job' {
        $lines = (New-Background '      - run: c') + @(
            '  other:', '    name: Other', '    runs-on: x', '    timeout-minutes: 5', '    steps:', '      - wait: a')
        Get-FormProblem $lines | Should-BeLikeString '23: parallel: *'
    }

    It 'refuses <Key> in an action' -ForEach @(
        @{ Key = 'background: true' }
        @{ Key = 'wait: a' }
        @{ Key = 'wait-all:' }
        @{ Key = 'cancel: a' }
        @{ Key = 'parallel:' }
    ) {
        Get-FormProblem (New-FormAction "    - $Key") -Path '.github/actions/a/action.yml' |
            Should-BeLikeString '5: parallel: GitHub does not allow *'
    }

    It 'takes a waiver' {
        $step = '      # workflow-form: allow-parallel - the id comes from a matrix', '      - wait: c'
        Get-FormProblem (New-Background $step) | Should-BeCollection @()
    }
}
