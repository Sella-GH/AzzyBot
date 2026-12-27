#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleTest'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-UseNamedErrorFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'an assertion for any error'; Code = '{ Get-A } | Should-Throw' }
        @{ Case = 'an assertion with only a type'; Code = '{ Get-A } | Should-Throw -ExceptionType ([System.IO.IOException])' }
        @{ Case = 'an assertion with only a reason'; Code = '{ Get-A } | Should-Throw -Because ''it is gone''' }
    ) {
        @(Find-Sample 'UseNamedError' $Code 'tests/a.Tests.ps1') | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a message'; Code = '{ Get-A } | Should-Throw -ExceptionMessage ''*gone*''' }
        @{ Case = 'a message without the name of its parameter'; Code = '{ Get-A } | Should-Throw ''*gone*''' }
        @{ Case = 'an ID'; Code = '{ Get-A } | Should-Throw -FullyQualifiedErrorId ''Gone,Get-A''' }
        @{ Case = 'a shortened name'; Code = '{ Get-A } | Should-Throw -ExceptionM ''*gone*''' }
        @{ Case = 'a splatted table'; Code = '{ Get-A } | Should-Throw @expected' }
        @{ Case = 'another assertion'; Code = 'Get-A | Should-BeTrue' }
    ) {
        @(Find-Sample 'UseNamedError' $Code 'tests/a.Tests.ps1') | Should-BeCollection -Count 0
    }
}
