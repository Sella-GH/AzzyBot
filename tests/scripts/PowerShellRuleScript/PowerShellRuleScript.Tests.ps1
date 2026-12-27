#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleScript'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-UseStrictModeFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a script without both'; Name = 'scripts/a.ps1'; Code = 'Write-Output 1' }
        @{ Case = 'a module without Stop'; Name = 'scripts/a.psm1'; Code = 'Set-StrictMode -Version Latest' }
        @{ Case = 'a version that is a number'; Name = 'scripts/a.ps1'; Code = 'Set-StrictMode -Version 3.0', '$ErrorActionPreference = "Stop"' }
        @{ Case = 'a test that loads no helpers'; Name = 'tests/a.Tests.ps1'; Code = 'BeforeAll { $a = 1 }' }
        @{ Case = 'a test that loads them at its top'; Name = 'tests/a.Tests.ps1'; Code = '. (Join-Path $PSScriptRoot ''../TestHelpers.ps1'')' }
        @{ Case = 'a test that loads only helpers of its own'; Name = 'tests/a.Tests.ps1'; Code = 'BeforeAll { . "$PSScriptRoot/../OtherTestHelpers.ps1" }' }
        @{ Case = 'the helpers of the tests without both'; Name = 'tests/TestHelpers.ps1'; Code = 'Write-Output 1' }
        @{ Case = 'both only inside a function'; Name = 'scripts/a.psm1'; Code = 'function Get-A { Set-StrictMode -Version Latest; $ErrorActionPreference = "Stop" }' }
    ) {
        @(Find-Sample 'UseStrictMode' $Code $Name) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a module with both'; Name = 'scripts/a.psm1'; Code = 'Set-StrictMode -Version Latest', '$ErrorActionPreference = ''Stop''' }
        @{
            Case = 'a script with both after its parameters'
            Name = 'scripts/a.ps1'
            Code = 'param()', 'Set-StrictMode -Version:Latest', '$ErrorActionPreference = [System.Management.Automation.ActionPreference]::Stop'
        }
        @{ Case = 'a test that loads the helpers in BeforeAll'; Name = 'tests/a.Tests.ps1'; Code = 'BeforeAll { . (Join-Path $PSScriptRoot ''../TestHelpers.ps1'') }' }
        @{ Case = 'a file that others load'; Name = 'tests/Helpers.ps1'; Code = 'Write-Output 1' }
    ) {
        @(Find-Sample 'UseStrictMode' $Code $Name) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseRequiredVersionFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a script without one'; Code = 'Write-Output 1' }
        @{ Case = 'an older version'; Code = '#Requires -Version 7.4', 'Write-Output 1' }
    ) {
        @(Find-Sample 'UseRequiredVersion' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'the version'; Name = 'scripts/a.ps1'; Code = '#Requires -Version 7.6', 'Write-Output 1' }
        @{ Case = 'a newer version'; Name = 'scripts/a.ps1'; Code = '#Requires -Version 8.0', 'Write-Output 1' }
        @{ Case = 'a module'; Name = 'scripts/a.psm1'; Code = 'Write-Output 1' }
        @{ Case = 'a test'; Name = 'tests/a.Tests.ps1'; Code = 'Write-Output 1' }
    ) {
        @(Find-Sample 'UseRequiredVersion' $Code $Name) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseScriptHelpFinding' {
    It 'reports <Case> and says <Expected>' -ForEach @(
        @{ Case = 'a script without a help'; Expected = '*comment-based help*'; Code = 'param([string]$Name)' }
        @{ Case = 'a help without a synopsis'; Expected = '*.SYNOPSIS*'; Code = '<#', '.DESCRIPTION', 'a', '#>', 'param()' }
        @{
            Case = 'a missing blank line'
            Expected = '*blank line*'
            Code = '#Requires -Version 7.6', '<#', '.SYNOPSIS', 'a', '#>', 'param()'
        }
        @{
            Case = 'a parameter without a description'
            Expected = '*-Path*'
            Code = '<#', '.SYNOPSIS', 'a', '.PARAMETER Name', 'b', '#>', 'param([string]$Name, [string]$Path)'
        }
        @{ Case = 'an empty description'; Expected = '*-Name*'; Code = '<#', '.SYNOPSIS', 'a', '.PARAMETER Name', '#>', 'param([string]$Name)' }
    ) {
        $found = @(Find-Sample 'UseScriptHelp' $Code)
        $found | Should-BeCollection -Count 1 -ErrorAction Stop
        $found[0].Message | Should-BeLikeString $Expected
    }

    It 'allows <Case>' -ForEach @(
        @{
            Case = 'a help behind a blank line'
            Name = 'scripts/a.ps1'
            Code = '#Requires -Version 7.6', '', '<#', '.SYNOPSIS', 'a', '.PARAMETER Name', 'b', '#>', 'param([string]$Name)'
        }
        @{
            Case = 'a comment in front of a parameter'
            Name = 'scripts/a.ps1'
            Code = '<#', '.SYNOPSIS', 'a', '#>', 'param(', '    # b', '    [string]$Name', ')'
        }
        @{ Case = 'a module'; Name = 'scripts/a.psm1'; Code = 'function Get-A { }' }
        @{ Case = 'a test'; Name = 'tests/a.Tests.ps1'; Code = 'param()' }
    ) {
        @(Find-Sample 'UseScriptHelp' $Code $Name) | Should-BeCollection -Count 0
    }
}
