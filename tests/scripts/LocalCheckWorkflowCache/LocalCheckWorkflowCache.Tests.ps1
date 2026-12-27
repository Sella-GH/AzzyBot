#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../WorkflowTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowForm'

    $script:Cache = '      - uses: actions/cache@0000000000000000000000000000000000000000 # v4.0.0'
}

Describe 'The rule cache' {
    Context 'for a value' {
        It 'passes <Mode>' -ForEach @(
            @{ Mode = 'read' }
            @{ Mode = 'write' }
            @{ Mode = 'write-only' }
            @{ Mode = 'none' }
        ) {
            Get-FormProblem (New-FormWorkflow -Head "cache-mode: $Mode") | Should-BeCollection @()
        }

        It 'refuses another one at the top and at a job' {
            Get-FormProblem (New-FormWorkflow -Head 'cache-mode: all') | Should-BeLikeString '5: cache: cache-mode: all is no value*'
            Get-FormProblem (New-FormWorkflow -Job '    cache-mode: readonly') | Should-BeLikeString '10: cache: cache-mode: readonly is no value*'
        }
    }

    Context 'for a job that uses a cache' {
        It 'wants a cache-mode for <Case>' -ForEach @(
            @{ Case = 'actions/cache'; Step = @('      - uses: actions/cache@0000000000000000000000000000000000000000 # v4.0.0') }
            @{ Case = 'its restore'; Step = @('      - uses: actions/cache/restore@0000000000000000000000000000000000000000 # v4.0.0') }
            @{ Case = 'CodeQL'; Step = @('      - uses: github/codeql-action/analyze@0000000000000000000000000000000000000000 # v4.0.0') }
            @{ Case = 'Buildx'; Step = @('      - uses: docker/setup-buildx-action@0000000000000000000000000000000000000000 # v4.0.0') }
            @{ Case = 'a step of a group'; Step = @('      - parallel:', '          - run: a', '          - uses: actions/cache@0000000000000000000000000000000000000000 # v4.0.0') }
            @{ Case = 'the input cache'; Step = @('      - uses: owner/name@0000000000000000000000000000000000000000 # v1.0.0', '        with:', '          cache: npm') }
            @{ Case = 'the input cache-to in braces'; Step = @('      - uses: owner/name@0000000000000000000000000000000000000000 # v1.0.0', '        with: { cache-to: type=gha }') }
        ) {
            Get-FormProblem (New-FormWorkflow -Step $Step) | Should-BeLikeString '6: cache: the job build uses a cache with *'
        }

        It 'passes <Case>' -ForEach @(
            @{ Case = 'a mode at the job'; Job = @('    cache-mode: read'); Head = @(); Step = @('      - uses: actions/cache@0000000000000000000000000000000000000000 # v4.0.0') }
            @{ Case = 'a mode at the top'; Job = @(); Head = @('cache-mode: none'); Step = @('      - uses: actions/cache@0000000000000000000000000000000000000000 # v4.0.0') }
            @{ Case = 'an input that switches the cache off'; Job = @(); Head = @(); Step = @('      - uses: owner/name@0000000000000000000000000000000000000000 # v1.0.0', '        with:', '          cache: false', '          cache-from: ''''') }
            @{ Case = 'no cache'; Job = @(); Head = @(); Step = @('      - run: actions/cache') }
        ) {
            Get-FormProblem (New-FormWorkflow -Job $Job -Head $Head -Step $Step) | Should-BeCollection @()
        }

        It 'reads the own actions that a step uses, also through another one' {
            Set-RepositoryFile $TestDrive '.github/actions/outer/action.yml' (New-FormAction '    - uses: $/.github/actions/inner')
            Set-RepositoryFile $TestDrive '.github/actions/inner/action.yaml' (New-FormAction '    - uses: $/.github/actions/outer', '    - uses: actions/cache@v4')
            Get-FormProblem (New-FormWorkflow -Step '      - uses: $/.github/actions/outer') |
                Should-BeLikeString '6: cache: *with actions/cache in $/.github/actions/inner in $/.github/actions/outer *'
        }

        It 'takes a waiver' {
            $lines = New-FormWorkflow -Step $Cache
            $lines = $lines[0..4] + '  # workflow-form: allow-cache - the default is right here' + $lines[5..($lines.Count - 1)]
            Get-FormProblem $lines | Should-BeCollection @()
        }
    }

    Context 'for a called workflow' {
        It 'wants no cache-mode for a job that uses a cache' {
            Get-FormProblem (New-FormWorkflow -On 'on: workflow_call' -Step $Cache) | Should-BeCollection @()
            Get-FormProblem (New-FormWorkflow -On 'on: workflow_call' -Head 'cache-mode: none') | Should-BeCollection @()
        }

        It 'refuses <Mode>' -ForEach @(
            @{ Mode = 'read' }
            @{ Mode = 'write' }
        ) {
            Get-FormProblem (New-FormWorkflow -On 'on: [push, workflow_call]' -Job "    cache-mode: $Mode") |
                Should-BeLikeString '10: cache: a called workflow*'
        }
    }

    Context 'for an event that a stranger can cause' {
        It 'refuses <Mode> on <Event>' -ForEach @(
            @{ Mode = 'write'; Event = 'pull_request' }
            @{ Mode = 'write-only'; Event = 'issues' }
        ) {
            Get-FormProblem (New-FormWorkflow -On "on: [push, $Event]" -Head "cache-mode: $Mode") |
                Should-BeLikeString "5: cache: a stranger can cause $Event,*"
        }

        It 'passes <Mode> on <On>' -ForEach @(
            @{ Mode = 'write'; On = 'on: [push, schedule, workflow_dispatch, repository_dispatch, release, create]' }
            @{ Mode = 'read'; On = 'on: pull_request' }
            @{ Mode = 'none'; On = 'on: pull_request' }
        ) {
            Get-FormProblem (New-FormWorkflow -On $On -Head "cache-mode: $Mode") | Should-BeCollection @()
        }
    }

    Context 'for a workflow that publishes' {
        It 'wants cache-mode: none at the top and nothing else at a job' {
            Get-FormProblem (New-FormWorkflow -Step $Cache) -Publish 'a.yml' | Should-BeLikeString '1: cache: this workflow publishes*'
            Get-FormProblem (New-FormWorkflow -Head 'cache-mode: read') -Publish 'a.yml' | Should-BeLikeString '5: cache: this workflow publishes*'
            Get-FormProblem (New-FormWorkflow -Head 'cache-mode: none' -Job '    cache-mode: write') -Publish 'a.yml' |
                Should-BeLikeString '11: cache: this workflow publishes*'
            Get-FormProblem (New-FormWorkflow -Head 'cache-mode: none' -Step $Cache) -Publish 'a.yml' | Should-BeCollection @()
        }

        It 'refuses a name that no workflow has' {
            Get-FormProblem (New-FormWorkflow) -Publish 'A.yml', 'release.yml' |
                Should-BeCollection -Count 2
            Get-FormProblem (New-FormWorkflow) -Publish 'release.yml' |
                Should-BeLikeString 'scripts/LocalCheckProject.psm1:1: cache: Publish names release.yml,*'
        }

        It 'takes a waiver' {
            $lines = @('# workflow-form: allow-cache - it publishes a report that nothing runs') + (New-FormWorkflow)
            Get-FormProblem $lines -Publish 'a.yml' | Should-BeCollection @()
        }
    }
}
