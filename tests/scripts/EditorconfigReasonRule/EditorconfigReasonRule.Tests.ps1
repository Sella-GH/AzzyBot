#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'ConventionFinding', 'EditorconfigReasonRule'

    function script:Get-Line
    {
        [CmdletBinding()]
        [OutputType([int])]
        param([string[]]$Line, [string]$Path = '.editorconfig')

        return Find-EditorconfigReasonFinding -Lines $Line -RelativePath $Path | ForEach-Object { $_.Line }
    }
}

Describe 'editorconfig-reason' {
    It 'reports <Name>' -ForEach @(
        @{
            Name = 'a rule that is off with only its title'
            Line = @('## IDE0047: Remove unnecessary parentheses', 'dotnet_diagnostic.IDE0047.severity = none')
            Expected = @(2)
        }
        @{
            Name = 'a rule that is off without a comment'
            Line = @('', 'dotnet_diagnostic.IDE0047.severity = none')
            Expected = @(2)
        }
        @{
            Name = 'a section header above the title as no reason'
            Line = @('# Roslynator', '## Title', 'dotnet_diagnostic.rcs0012.severity = none')
            Expected = @(3)
        }
        @{
            Name = 'a category that is off without a reason'
            Line = @('dotnet_analyzer_diagnostic.category-Style.severity = none')
            Expected = @(1)
        }
        @{
            Name = 'all rules that are off without a reason'
            Line = @('dotnet_analyzer_diagnostic.severity = none')
            Expected = @(1)
        }
        @{
            Name = 'a rule that is off with a comment on its own line'
            Line = @('dotnet_diagnostic.CA1000.severity = none # noisy')
            Expected = @(1)
        }
        @{
            Name = 'a doubled rule without the rule that stays on'
            Line = @('## Title', '## This one is doubled', 'dotnet_diagnostic.rcs1016.severity = none')
            Expected = @(3)
        }
        @{
            Name = 'a doubled rule whose reason names only a platform'
            Line = @('## Title', '## This one is doubled on net10 and win-x64', 'dotnet_diagnostic.A1.severity = none')
            Expected = @(3)
        }
    ) {
        Get-Line $Line | Should-BeCollection $Expected
    }

    It 'leaves <Name> alone' -ForEach @(
        @{ Name = 'a rule with a reason'; Line = @('## Title', '## Off: it contradicts another rule.', 'dotnet_diagnostic.A1.severity = none') }
        @{ Name = 'a doubled rule that names the other'; Line = @('## Title', '## This one is doubled (CA1860)', 'dotnet_diagnostic.A1.severity = none') }
        @{
            Name = 'a doubled rule that names the other in a sentence'
            Line = @('## Title', '## Doubled by CA1822, which stays on.', 'dotnet_diagnostic.A1.severity = none')
        }
        @{
            Name = 'a doubled rule that names one of another analyser'
            Line = @('## Title', '## Doubled by xUnit1004, which stays on.', 'dotnet_diagnostic.A1.severity = none')
        }
        @{ Name = 'a rule that is on'; Line = @('## Title', 'dotnet_diagnostic.A1.severity = warning') }
        @{ Name = 'a block with a section header and a reason'; Line = @('# Group', '## Title', '## Reason.', 'dotnet_diagnostic.A1.severity = none') }
    ) {
        Get-Line $Line | Should-BeCollection @()
    }

    It 'reads only a file named .editorconfig' {
        Get-Line @('## Title', 'dotnet_diagnostic.A1.severity = none') 'src/Directory.Build.props' |
            Should-BeCollection @()
        Get-Line @('## Title', 'dotnet_diagnostic.A1.severity = none') 'tests/X/.editorconfig' | Should-BeCollection @(2)
    }
}
