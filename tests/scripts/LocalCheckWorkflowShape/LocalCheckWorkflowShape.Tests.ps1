#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../WorkflowTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowForm'

    $script:Action = '.github/actions/a/action.yml'
    $script:Head = 'on: workflow_call', 'permissions: {}'
}

Describe 'The rules of how a file is written' {
    Context 'name' {
        It 'refuses a workflow, an action and a job without a name' {
            Get-FormProblem ($Head + 'jobs:') | Should-BeLikeString '1: name: the workflow has no name*'
            Get-FormProblem @('name:', 'runs:') -Path $Action | Should-BeLikeString '1: name: the action has no name*'
            $job = 'name: A', 'on: workflow_call', 'permissions: {}', 'jobs:', '  call:', '    uses: $/.github/workflows/b.yml'
            Get-FormProblem $job | Should-BeLikeString '5: name: the job call has no name*'
        }

        It 'passes a name in quotes and a name below the jobs' {
            Get-FormProblem (@('on: workflow_call', 'permissions: {}', 'jobs:', 'name: "A"')) | Should-BeCollection @()
            Get-FormProblem @('name: A', 'runs:') -Path $Action | Should-BeCollection @()
        }

        It 'takes a waiver' {
            $lines = @('# workflow-form: allow-name - GitHub shows the path, which says enough') + $Head + 'jobs:'
            Get-FormProblem $lines | Should-BeCollection @()
        }
    }

    Context 'form' {
        It 'refuses <Case>, which it cannot read' -ForEach @(
            @{ Case = 'a line that is no key'; Lines = @('jobs:', 'what is this'); Line = 5 }
            @{ Case = 'braces that are never closed'; Lines = @('env: { a: b', 'jobs:'); Line = 4 }
            @{ Case = 'a quote that is never closed'; Lines = @('run-name: "a', 'jobs:'); Line = 4 }
            @{ Case = 'jobs in braces on the next line'; Lines = @('jobs:', '  { one: { runs-on: x } }'); Line = 4 }
            @{ Case = 'a group of steps in brackets'; Lines = @('jobs:', '  one:', '    name: One', '    uses: $/a.yml', '    steps:', '      - parallel: [{ run: a }]'); Line = 9 }
            @{ Case = 'steps in brackets on the next line'; Lines = @('jobs:', '  one:', '    name: One', '    uses: $/a.yml', '    steps:', '      [{ run: a }]'); Line = 8 }
        ) {
            Get-FormProblem (@('name: A') + $Head + $Lines) | Should-BeLikeString "${Line}: form: *"
        }

        It 'passes what only looks like braces or a key' {
            $lines = @(
                'name: A', 'on:', '  workflow_call:', '    outputs:', '      a:', '        description: >', '          jobs: {',
                '          what is this', '        value: "steps: [', '          b"', 'permissions: {}', 'defaults:',
                '  run: { shell: bash }', 'jobs:'
            )
            Get-FormProblem $lines | Should-BeCollection @()
        }

        It 'takes a waiver' {
            $lines = @('name: A') + $Head + @('jobs:', '  # workflow-form: allow-form - it is one line', '  one: { uses: $/a.yml }')
            Get-FormProblem $lines | Should-BeCollection @()
        }
    }
}
