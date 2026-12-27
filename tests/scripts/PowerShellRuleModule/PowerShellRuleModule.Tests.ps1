#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleModule'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-UseExportListFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a module without a list'; Code = 'function Get-A { }' }
        @{ Case = 'two lists'; Code = 'Export-ModuleMember -Function Get-A', 'Export-ModuleMember -Function Get-B' }
        @{ Case = 'a list that does not end the module'; Code = 'Export-ModuleMember -Function Get-A', 'function Get-A { }' }
        @{ Case = 'a list without -Function'; Code = 'Export-ModuleMember Get-A' }
        @{ Case = '-Function without names'; Code = 'Export-ModuleMember -Function' }
        @{ Case = 'a wildcard'; Code = 'Export-ModuleMember -Function Get-*' }
        @{ Case = 'a wildcard among names'; Code = 'Export-ModuleMember -Function @("Get-A", "*")' }
    ) {
        @(Find-Sample 'UseExportList' $Code 'scripts/a.psm1') | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'one list at the end'; Name = 'scripts/a.psm1'; Code = 'function Get-A { }', 'Export-ModuleMember -Function Get-A, Get-B' }
        @{ Case = 'a list in a variable'; Name = 'scripts/a.psm1'; Code = 'Export-ModuleMember -Function $names' }
        @{ Case = 'a script without one'; Name = 'scripts/a.ps1'; Code = 'function Get-A { }' }
    ) {
        @(Find-Sample 'UseExportList' $Code $Name) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidOwnTypeFinding' {
    It 'reports <Code>' -ForEach @(
        @{ Code = 'class A { }' }
        @{ Code = 'enum B { One }' }
    ) {
        @(Find-Sample 'AvoidOwnType' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Code>' -ForEach @(
        @{ Code = '$a = [pscustomobject]@{ Name = 1 }' }
        @{ Code = 'param([ValidateSet("One")][string]$Name)' }
    ) {
        @(Find-Sample 'AvoidOwnType' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseOutputsHelpFinding' {
    BeforeAll {
        # A module that exports one function with the lines of its help and the stated type of its result
        function script:New-Sample
        {
            [CmdletBinding()]
            [OutputType([string])]
            param([string]$Type, [string[]]$Help = @('.SYNOPSIS', 'A thing.'), [string]$Exported = 'Get-A')

            return @('function Get-A', '{', '<#') + $Help + @('#>', "[OutputType($Type)]", 'param()', '}', "Export-ModuleMember -Function $Exported")
        }
    }

    It 'reports <Type> without .OUTPUTS' -ForEach @(
        @{ Type = '[pscustomobject]' }
        @{ Type = '[pscustomobject[]]' }
        @{ Type = '[System.Collections.Generic.List[pscustomobject]]' }
        @{ Type = '''System.Management.Automation.PSCustomObject''' }
    ) {
        $found = @(Find-Sample 'UseOutputsHelp' (New-Sample $Type) 'scripts/a.psm1')
        $found | Should-BeCollection -Count 1 -ErrorAction Stop
        $found[0].Message | Should-MatchString 'Get-A'
    }

    It 'reports an exported function without any help' {
        @(
            Find-Sample 'UseOutputsHelp' 'function Get-A { [OutputType([pscustomobject])] param() }',
            'Export-ModuleMember -Function Get-B, Get-A' 'scripts/a.psm1'
        ) |
            Should-BeCollection -Count 1
    }

    It 'allows .OUTPUTS with the members' {
        $sample = New-Sample '[pscustomobject]' @('.SYNOPSIS', 'A thing.', '.OUTPUTS', 'System.Management.Automation.PSCustomObject with Name.')
        @(Find-Sample 'UseOutputsHelp' $sample 'scripts/a.psm1') | Should-BeCollection -Count 0
    }

    It 'allows a function that returns <Type>' -ForEach @(
        @{ Type = '[string]' }
        @{ Type = '[System.IO.FileInfo]' }
    ) {
        @(Find-Sample 'UseOutputsHelp' (New-Sample $Type) 'scripts/a.psm1') | Should-BeCollection -Count 0
    }

    It 'allows a function that the module does not export' {
        @(Find-Sample 'UseOutputsHelp' (New-Sample '[pscustomobject]' -Exported 'Get-B') 'scripts/a.psm1') |
            Should-BeCollection -Count 0
    }

    It 'reads no script' {
        @(Find-Sample 'UseOutputsHelp' (New-Sample '[pscustomobject]')) | Should-BeCollection -Count 0
    }
}
