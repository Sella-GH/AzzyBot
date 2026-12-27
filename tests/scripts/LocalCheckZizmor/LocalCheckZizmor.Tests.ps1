#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckZizmor', 'LocalCheckRun', 'LocalCheckDefinition'

    # A repository with one workflow around the given lines, and with the shared settings
    function script:New-WorkflowContext
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string[]]$Step, [string]$Start = 'push')

        $lines = @(
            'name: CI', "on: $Start", 'permissions: {}', 'jobs:', '  a:', '    name: A', '    runs-on: ubuntu-latest', '    steps:'
        ) + $Step

        return New-TestContext (New-TestDefinition) (New-Repository 'zizmor' @{
                '.github/workflows/ci.yml' = $lines
                '.github/zizmor.yml' = Get-Content -LiteralPath (Join-Path $script:Root '.github/zizmor.yml')
            })
    }
}

Describe 'Invoke-ZizmorStep' {
    It 'passes without a workflow and needs no tool' {
        Mock -ModuleName LocalCheckZizmor Install-PinnedTool { throw 'not needed' }
        $own = New-TestContext (New-TestDefinition) (New-Repository 'zizmor' @{ '.github/dependabot.yml' = 'version: 2' })
        $result = Invoke-ZizmorStep $own (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString 'no workflow'
    }

    It 'stays offline, whatever the machine sets' {
        Mock -ModuleName LocalCheckZizmor Install-PinnedTool { "the $Name" }
        Mock -ModuleName LocalCheckZizmor Invoke-Logged { 0 }
        $saved = $env:ZIZMOR_CONFIG
        $env:ZIZMOR_CONFIG = 'other.yml'
        try
        {
            (Invoke-ZizmorStep (New-WorkflowContext '      - run: a') (New-LogFile)).Status | Should-BeString 'PASS'
        }
        finally
        {
            $env:ZIZMOR_CONFIG = $saved
        }
        Should-Invoke Invoke-Logged -ModuleName LocalCheckZizmor -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'the zizmor' -and $Arguments -ccontains '--offline' -and $Arguments -ccontains '--config=.github/zizmor.yml' -and
            @('GH_TOKEN', 'GITHUB_TOKEN', 'ZIZMOR_CONFIG' | Where-Object { -not $Environment.Contains($_) -or $null -ne $Environment[$_] }).Count -eq 0
        }
    }

    It 'fails with the exit code <Code> and says <Detail>' -ForEach @(
        @{ Code = 1; Detail = 'exit code 1' }
        @{ Code = 11; Detail = 'findings in the log' }
        @{ Code = 14; Detail = 'findings in the log' }
    ) {
        Mock -ModuleName LocalCheckZizmor Install-PinnedTool { "the $Name" }
        Mock -ModuleName LocalCheckZizmor Invoke-Logged { $Code }
        $before = (Get-Location).Path
        $result = Invoke-ZizmorStep (New-WorkflowContext '      - run: a') (New-LogFile)
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString $Detail
        (Get-Location).Path | Should-BeString $before
    }

    It 'passes <Case>' -Tag 'Network' -ForEach @(
        @{ Case = 'the new keys and an own action at $/'; Step = @('      - uses: $/.github/actions/a', '        background: true', '      - wait-all:') }
        @{ Case = 'what the step Workflow form refuses'; Step = @('      - uses: actions/checkout@v7', '      - uses: ./.github/actions/a') }
        @{ Case = 'a finding with a waiver'; Start = 'pull_request_target # zizmor: ignore[dangerous-triggers] it runs no code of others'; Step = '      - run: a' }
    ) {
        $log = New-LogFile
        $start = $_.ContainsKey('Start') ? $_.Start : 'push'
        $result = Invoke-ZizmorStep (New-WorkflowContext $Step $start) $log
        $result.Status | Should-BeString 'PASS' -Because (Get-Content -Raw $log)
    }

    It 'fails on <Case>' -Tag 'Network' -ForEach @(
        @{ Case = 'a dangerous event'; Start = 'pull_request_target'; Step = '      - run: a'; Text = 'dangerous-triggers' }
        @{ Case = 'a file that it cannot read'; Start = '['; Step = '      - run: a'; Text = 'ci.yml' }
    ) {
        $log = New-LogFile
        (Invoke-ZizmorStep (New-WorkflowContext $Step $Start) $log).Status | Should-BeString 'FAIL'
        Get-Content -Raw $log | Should-MatchString ([regex]::Escape($Text))
    }
}
