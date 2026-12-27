#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

# test-graph: allow-file - The names are files of a repository of the test, which holds copies.
BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'PowerShellCheckTestHelpers.ps1')

    # The pins with another version of one tool
    function script:Get-ChangedPin
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Name)

        $pins = Get-Content -Raw -LiteralPath (Join-Path $script:Scripts 'tool-pins.json') | ConvertFrom-Json
        $pins.$Name.version = '0.0.1'

        return ConvertTo-Json -InputObject $pins -Depth 10
    }
}

Describe 'Test-PowerShell.ps1' {
    It 'analyses every file when <Path> differs, which <Because>' -ForEach @(
        @{ Path = 'PSScriptAnalyzerSettings.psd1'; Because = 'holds the settings' }
        @{ Path = 'scripts/Test-PowerShell.ps1'; Because = 'is the check' }
        @{ Path = 'scripts/PowerShellRuleText.psm1'; Because = 'the rules of our own load' }
        @{ Path = 'scripts/LocalCheckStorage.psm1'; Because = 'a module of the check loads through another one' }
    ) {
        $repository = New-CheckedRepository 'ps-judge' @{ 'unchanged.ps1' = 'Write-Output "a";' }
        Add-Content -LiteralPath (Join-Path $repository $Path) -Value '# a change'

        $run = Invoke-HeldCheck $repository

        $run.Line[0] |
            Should-BeString -CaseSensitive "Every file is analysed, because $Path differs from main." -Because (
                $run.Line -join "`n")
        @($run.Line -cmatch '^unchanged\.ps1:1: \[PSAvoidSemicolonsAsLineTerminators\]') | Should-BeCollection -Count 1
    }

    It 'analyses every file when the pin of the analyser differs' {
        $repository = New-CheckedRepository 'ps-pin' @{
            'unchanged.ps1' = 'Write-Output "a";'
            'scripts/tool-pins.json' = (Get-ChangedPin 'psscriptanalyzer')
        }
        Copy-Item -LiteralPath (Join-Path $script:Scripts 'tool-pins.json') -Destination (Join-Path $repository 'scripts')

        $run = Invoke-HeldCheck $repository

        $run.Line[0] |
            Should-BeString -CaseSensitive -Because ($run.Line -join "`n") (
                'Every file is analysed, because the pin of PSScriptAnalyzer differs from main.')
        @($run.Line -cmatch '^unchanged\.ps1:1: \[PSAvoidSemicolonsAsLineTerminators\]') | Should-BeCollection -Count 1
    }

    It 'analyses only the changed files when the pin of another tool and a module that the check does not load differ' {
        $repository = New-CheckedRepository 'ps-unloaded' @{
            'unchanged.ps1' = 'Write-Output "a";'
            'scripts/Other.psm1' = 'Write-Output ''a'''
        }
        Set-RepositoryFile $repository 'scripts/tool-pins.json' (Get-ChangedPin 'gitleaks')
        Set-RepositoryFile $repository 'scripts/Other.psm1' 'Write-Output "a";'

        $run = Invoke-HeldCheck $repository

        $run.Line[0] |
            Should-BeString -CaseSensitive 'Only the files that differ from main are analysed.' -Because (
                $run.Line -join "`n")
        @($run.Line -cmatch '^unchanged\.ps1:') | Should-BeCollection -Count 0
        @($run.Line -cmatch '^scripts/Other\.psm1:1: \[PSAvoidSemicolonsAsLineTerminators\]') |
            Should-BeCollection -Count 1
    }
}
