#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../WorkflowTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowForm'

    # A workflow whose concurrency key is the given lines, the first in line 4
    function script:New-Grouped
    {
        [CmdletBinding()]
        [OutputType([string[]])]
        param([string[]]$Concurrency)

        return @('name: A', 'on: push', 'permissions: {}') + $Concurrency + @('jobs:')
    }
}

Describe 'The rules of a run' {
    Context 'queue' {
        It 'passes <Case>' -ForEach @(
            @{ Case = 'a group that cancels'; Lines = @('  cancel-in-progress: true') }
            @{ Case = 'a group that cancels, with single'; Lines = @('  cancel-in-progress: true', '  queue: single') }
            @{ Case = 'a waiting group with max'; Lines = @('  cancel-in-progress: false', '  queue: max') }
            @{ Case = 'a group without cancel-in-progress with single'; Lines = @('  queue: single') }
            @{ Case = 'an expression, which needs no queue'; Lines = @('  cancel-in-progress: ${{ github.event_name == ''pull_request'' }}') }
            @{ Case = 'an expression with max'; Lines = @('  cancel-in-progress: ${{ inputs.cancel }}', '  queue: max') }
        ) {
            Get-FormProblem (New-Grouped (@('concurrency:', '  group: a') + $Lines)) | Should-BeCollection @()
        }

        It 'refuses <Case>' -ForEach @(
            @{ Case = 'the short form'; Lines = @('concurrency: a'); Expected = '4: queue: a run that waits*' }
            @{ Case = 'a waiting group without queue'; Lines = @('concurrency:', '  group: a', '  cancel-in-progress: false'); Expected = '4: queue: a run that waits*' }
            @{ Case = 'a group without cancel-in-progress'; Lines = @('concurrency:', '  group: a'); Expected = '4: queue: a run that waits*' }
            @{ Case = 'a group in braces'; Lines = @('concurrency: { group: a }'); Expected = '4: queue: a run that waits*' }
            @{ Case = 'another value'; Lines = @('concurrency:', '  group: a', '  queue: all'); Expected = '6: queue: queue: all is no value*' }
            @{ Case = 'max beside a cancel'; Lines = @('concurrency:', '  group: a', '  queue: max', '  cancel-in-progress: true'); Expected = '6: queue: queue: max keeps*' }
        ) {
            Get-FormProblem (New-Grouped $Lines) | Should-BeLikeString $Expected
        }

        It 'reads the group of a job' {
            Get-FormProblem (New-FormWorkflow -Job '    concurrency: deploy') | Should-BeLikeString '10: queue: *'
        }

        It 'takes a waiver' {
            Get-FormProblem (New-Grouped '# workflow-form: allow-queue - the newest run is the one that counts', 'concurrency: a') |
                Should-BeCollection @()
        }
    }

    Context 'group' {
        BeforeAll {
            # The findings of two workflows with these groups
            function script:Get-GroupProblem
            {
                [CmdletBinding()]
                [OutputType([string])]
                param([string]$First, [string]$Second, [string]$Comment = '#')

                $lines = @('name: A', 'on: push', 'permissions: {}', 'concurrency:')
                Set-RepositoryFile $TestDrive '.github/workflows/first.yml' ($lines + "  group: $First" + '  queue: max' + 'jobs:')
                Set-RepositoryFile $TestDrive '.github/workflows/second.yml' ($lines + "  group: $Second" + "  queue: max $Comment" + 'jobs:')

                return Get-WorkflowFormProblem -Root $TestDrive -Paths '.github/workflows/first.yml', '.github/workflows/second.yml'
            }
        }

        It 'refuses <Second> after <First>' -ForEach @(
            @{ First = 'release'; Second = 'release' }
            @{ First = 'Release'; Second = 'release' }
            @{ First = 'build-${{ github.ref }}'; Second = 'build-${{github.ref}}' }
            @{ First = '''build-${{ github.ref }}'''; Second = 'Build-${{  github.ref  }}' }
        ) {
            Get-GroupProblem $First $Second |
                Should-BeLikeString '.github/workflows/second.yml:5: group: .github/workflows/first.yml has a group of this name*'
        }

        It 'passes <Second> after <First>' -ForEach @(
            @{ First = 'release'; Second = 'deploy' }
            @{ First = 'build-${{ github.ref }}'; Second = 'build-${{ github.sha }}' }
            @{ First = '${{ github.workflow }}-${{ github.ref }}'; Second = '${{ github.workflow }}-${{ github.ref }}' }
        ) {
            Get-GroupProblem $First $Second | Should-BeCollection @()
        }

        It 'lets two jobs of one workflow share a group' {
            $lines = @(
                'name: A', 'on: push', 'permissions: {}', 'concurrency: { group: a, cancel-in-progress: true }', 'jobs:',
                '  one:', '    name: One', '    concurrency: { group: b, queue: max }', '    uses: $/.github/workflows/b.yml',
                '  two:', '    name: Two', '    concurrency: { group: b, queue: max }', '    uses: $/.github/workflows/b.yml'
            )
            Get-FormProblem $lines | Should-BeCollection @()
        }

        It 'takes a waiver in the later file' {
            Get-GroupProblem 'a' 'a' '' | Should-BeCollection -Count 1
            Set-RepositoryFile $TestDrive '.github/workflows/second.yml' @(
                'name: A', 'on: push', 'permissions: {}', 'concurrency:', '  # workflow-form: allow-group - both deploy to one site',
                '  group: a', '  queue: max', 'jobs:')
            Get-WorkflowFormProblem -Root $TestDrive -Paths '.github/workflows/first.yml', '.github/workflows/second.yml' |
                Should-BeCollection @()
        }
    }

    Context 'event' {
        It 'passes <On>' -ForEach @(
            @{ On = 'on: pull_request' }
            @{ On = 'on: [push, pull_request]' }
            @{ On = 'on: { push: { branches: [workflow_run] } }' }
        ) {
            Get-FormProblem (New-FormWorkflow -On $On) | Should-BeCollection @()
        }

        It 'refuses <Case>' -ForEach @(
            @{ Case = 'one event'; On = @('on: pull_request_target'); Line = 2 }
            @{ Case = 'a list'; On = @('on: [push, workflow_run]'); Line = 2 }
            @{ Case = 'a key'; On = @('on:', '  push:', '  workflow_run:', '    workflows: [CI]'); Line = 4 }
            @{ Case = 'an item'; On = @('on:', '- pull_request_target'); Line = 3 }
        ) {
            Get-FormProblem (New-FormWorkflow -On $On) | Should-BeLikeString "${Line}: event: *"
        }

        It 'takes a waiver' {
            $on = 'on: workflow_run # workflow-form: allow-event - it reads no file of the run before'
            Get-FormProblem (New-FormWorkflow -On $on) | Should-BeCollection @()
        }
    }

    Context 'schedule' {
        It 'passes the minute of <Cron>' -ForEach @(
            @{ Cron = '17 5 * * 1' }
            @{ Cron = '1-59/15 * * * *' }
            @{ Cron = '5,35 0 * * *' }
            @{ Cron = '10/10 * * * *' }
        ) {
            Get-FormProblem (New-FormWorkflow -On 'on:', '  schedule:', "    - cron: '$Cron'") | Should-BeCollection @()
        }

        It 'refuses the minute of <Cron>' -ForEach @(
            @{ Cron = '0 2 * * *' }
            @{ Cron = '00 2 * * *' }
            @{ Cron = '* * * * *' }
            @{ Cron = '*/15 * * * *' }
            @{ Cron = '0,30 * * * *' }
            @{ Cron = '30,0 * * * *' }
            @{ Cron = '0-10 * * * *' }
        ) {
            Get-FormProblem (New-FormWorkflow -On 'on:', '  schedule:', "  - cron: '$Cron'") |
                Should-BeLikeString '4: schedule: *'
        }

        It 'takes a waiver' {
            $on = 'on:', '  schedule:', '    # workflow-form: allow-schedule - the report is due at the full hour', "    - cron: '0 2 * * *'"
            Get-FormProblem (New-FormWorkflow -On $on) | Should-BeCollection @()
        }
    }
}
