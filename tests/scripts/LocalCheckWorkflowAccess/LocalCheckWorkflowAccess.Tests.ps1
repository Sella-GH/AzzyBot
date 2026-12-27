#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../WorkflowTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowForm'

    # A workflow with the given lines at the top, the first in line 3, and the given keys of its one job
    function script:New-Access
    {
        [CmdletBinding()]
        [OutputType([string[]])]
        param([string[]]$Head = 'permissions: {}', [string[]]$Job = @())

        return @('name: A', 'on: workflow_call') + $Head + @('jobs:', '  build:', '    name: Build') + $Job
    }
}

Describe 'The rules of what a job may do' {
    Context 'write' {
        It 'refuses <Case>' -ForEach @(
            @{ Case = 'a key'; Head = @('permissions:', '  contents: read', '  packages: write'); Line = 5 }
            @{ Case = 'write-all'; Head = @('permissions: write-all'); Line = 3 }
            @{ Case = 'braces'; Head = @('permissions: { contents: write }'); Line = 3 }
        ) {
            Get-FormProblem (New-Access -Head $Head) | Should-BeLikeString "${Line}: write: the workflow gives every job *"
        }

        It 'passes <Line>' -ForEach @(
            @{ Line = 'permissions: read-all' }
            @{ Line = 'permissions: { contents: read, actions: none }' }
        ) {
            Get-FormProblem (New-Access -Head $Line) | Should-BeCollection @()
        }

        It 'takes a waiver' {
            $head = '# workflow-form: allow-write - the one job of this file writes', 'permissions: write-all'
            Get-FormProblem (New-Access -Head $head) | Should-BeCollection @()
        }
    }

    Context 'reason' {
        It 'refuses <Case>' -ForEach @(
            @{ Case = 'a write without a comment'; Job = @('    permissions:', '      contents: write'); Line = 8 }
            @{ Case = 'write-all'; Job = @('    permissions: write-all'); Line = 7 }
            @{ Case = 'braces'; Job = @('    permissions: { contents: write }'); Line = 7 }
            @{ Case = 'a comment on the line above'; Job = @('    permissions:', '      # pushes', '      contents: write'); Line = 9 }
            @{ Case = 'a waiver of another rule'; Job = @('    permissions:', '      contents: write # workflow-form: allow-pin - x'); Line = 8 }
            @{ Case = 'an empty comment'; Job = @('    permissions:', '      contents: write #'); Line = 8 }
        ) {
            Get-FormProblem (New-Access -Job $Job) | Should-BeLikeString "${Line}: reason: *"
        }

        It 'passes <Case>' -ForEach @(
            @{ Case = 'a comment'; Job = @('    permissions:', '      contents: write # pushes the tag') }
            @{ Case = 'a comment before a waiver'; Job = @('    permissions:', '      contents: write # pushes # workflow-form: allow-pin - x') }
            @{ Case = 'a comment behind braces'; Job = @('    permissions: { contents: write } # pushes the tag') }
            @{ Case = 'a read'; Job = @('    permissions:', '      contents: read') }
        ) {
            Get-FormProblem (New-Access -Job $Job) | Should-BeCollection @()
        }

        It 'takes a waiver' {
            $job = '    permissions:', '      # workflow-form: allow-reason - the name of the job says it', '      contents: write'
            Get-FormProblem (New-Access -Job $job) | Should-BeCollection @()
        }
    }

    Context 'environment' {
        BeforeAll {
            # A job with a runner, the given keys and one step that has the value in env
            function script:New-Reading
            {
                [CmdletBinding()]
                [OutputType([string[]])]
                param([string]$Value, [string[]]$Job = @())

                return New-Access -Job (@('    runs-on: x', '    timeout-minutes: 5') + $Job +
                    @('    steps:', '      - env:', "          A: $Value", '        run: a'))
            }
        }

        It 'refuses <Value>' -ForEach @(
            @{ Value = '${{ secrets.TOKEN }}' }
            @{ Value = '${{ Secrets.token }}' }
            @{ Value = '${{ secrets[matrix.name] }}' }
            @{ Value = '${{ toJSON(secrets) }}' }
            @{ Value = '${{ format(''}}'', secrets.TOKEN) }}' }
        ) {
            Get-FormProblem (New-Reading $Value) | Should-BeLikeString '5: environment: the job build reads *'
        }

        It 'passes <Value>' -ForEach @(
            @{ Value = '${{ secrets.GITHUB_TOKEN }}' }
            @{ Value = '${{ secrets.github_token }}' }
            @{ Value = '${{ inputs.secrets }}' }
            @{ Value = '${{ ''secrets.TOKEN'' }}' }
            @{ Value = 'secrets.TOKEN' }
        ) {
            Get-FormProblem (New-Reading $Value) | Should-BeCollection @()
        }

        It 'reads a condition without braces and the script of a step' {
            $job = '    runs-on: x', '    timeout-minutes: 5', '    steps:', '      - if: secrets.A != ''''', '        run: a'
            Get-FormProblem (New-Access -Job $job) | Should-BeLikeString '5: environment: *'
        }

        It 'passes a job with an environment' {
            Get-FormProblem (New-Reading '${{ secrets.TOKEN }}' -Job '    environment: release') | Should-BeCollection @()
            Get-FormProblem (New-Reading '${{ secrets.TOKEN }}' -Job '    environment:', '      name: release') |
                Should-BeCollection @()
        }

        It 'leaves out a job that calls a workflow' {
            $job = '    uses: $/.github/workflows/b.yml', '    secrets:', '      TOKEN: ${{ secrets.TOKEN }}'
            Get-FormProblem (New-Access -Job $job) | Should-BeCollection @()
        }

        It 'refuses a stored secret in the env at the top at its own line' {
            $head = 'permissions: {}', 'env:', '  OWN: ${{ secrets.GITHUB_TOKEN }}', '  TOKEN: ${{ secrets.TOKEN }}'
            Get-FormProblem (New-Access -Head $head) | Should-BeLikeString '6: environment: secrets.TOKEN in the env at the top*'
        }

        It 'takes a waiver' {
            $lines = New-Reading '${{ secrets.TOKEN }}'
            $lines = $lines[0..3] + '  # workflow-form: allow-environment - the secret is one of the organisation' + $lines[4..($lines.Count - 1)]
            Get-FormProblem $lines | Should-BeCollection @()
        }
    }
}
