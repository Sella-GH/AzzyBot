#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../WorkflowTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowForm'
}

Describe 'The rule echo' -Tag 'Network' {
    It 'refuses it in <Case>' -ForEach @(
        @{ Case = 'one line'; Step = @('      - run: echo a'); Line = 11 }
        @{ Case = 'a block, at its line'; Step = @('      - name: a', '        run: |', '          printf a', '', '          a && echo b'); Line = 15 }
        @{ Case = 'a substitution'; Step = @('      - run: a="$(echo b)"'); Line = 11 }
        @{ Case = 'the shell sh'; Step = @('      - run: echo a', '        shell: sh'); Line = 11 }
        @{ Case = 'a shell with options'; Step = @('      - run: echo a', '        shell: bash --noprofile -e {0}'); Line = 11 }
        @{ Case = 'a group of steps'; Step = @('      - parallel:', '          - run: echo a'); Line = 12 }
    ) {
        Get-FormProblem (New-FormWorkflow -Step $Step) | Should-BeLikeString "${Line}: echo: Use printf*"
    }

    It 'refuses it in an action' {
        Get-FormProblem (New-FormAction '    - run: echo a', '      shell: bash') -Path '.github/actions/a/action.yml' |
            Should-BeLikeString '5: echo: *'
    }

    It 'passes <Case>' -ForEach @(
        @{ Case = 'printf'; Step = @('      - run: printf ''echo\n''') }
        @{ Case = 'the word in a comment'; Step = @('      - run: |', '          # no echo here', '          a') }
        @{ Case = 'the word in a here-document'; Step = @('      - run: |', '          cat << ''END''', '          echo a', '          END') }
        @{ Case = 'PowerShell'; Step = @('      - run: echo a', '        shell: pwsh') }
    ) {
        Get-FormProblem (New-FormWorkflow -Step $Step) | Should-BeCollection @()
    }

    It 'takes the shell from the defaults of the job before those of the workflow, and from a runner with Windows' {
        $pwsh = 'defaults:', '  run:', '    shell: pwsh'
        Get-FormProblem (New-FormWorkflow -Head $pwsh -Step '      - run: echo a') | Should-BeCollection @()
        Get-FormProblem (New-FormWorkflow -Head $pwsh -Job '    defaults: { run: { shell: bash } }' -Step '      - run: echo a') |
            Should-BeLikeString '15: echo: *'
        $lines = (New-FormWorkflow -Step '      - run: echo a').Replace('ubuntu-slim', 'windows-latest')
        Get-FormProblem $lines | Should-BeCollection @()
    }

    It 'reads a script with an expression, which only its own rule refuses' {
        Get-FormProblem (New-FormWorkflow -Step '      - run: printf "%s" "${{ github.sha }}" echo') |
            Should-BeLikeString '11: expression: *'
    }

    It 'names a script that it cannot read' {
        Get-FormProblem (New-FormWorkflow -Step '      - run: echo "') | Should-BeLikeString '11: echo: the check cannot read this script*'
    }

    It 'takes a waiver' {
        $step = '      # workflow-form: allow-echo - the program under test is called echo', '      - run: echo a'
        Get-FormProblem (New-FormWorkflow -Step $step) | Should-BeCollection @()
    }
}
