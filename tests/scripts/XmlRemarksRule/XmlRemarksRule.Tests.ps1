#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionCheck'
}

Describe 'xml-remarks' {
    It 'reports a remarks element in a C# documentation comment' {
        $repository = New-RuleRepository 'xml-remarks' 'remarks' @{
            'A.cs' = @('/// <summary>One.</summary>', '/// <remarks>', '/// More.', '/// </remarks>', 'class A { }')
        }
        Get-Rule $repository | Should-BeCollection @('A.cs:2:xml-remarks')
    }

    It 'leaves a summary, a plain comment and other file types alone' {
        $repository = New-RuleRepository 'xml-remarks' 'remarks-none' @{
            'A.cs' = @('/// <summary>One.</summary>', '// <remarks> is not documentation', 'class A { }')
            'a.md' = @('/// <remarks>')
        }
        Get-Rule $repository | Should-BeCollection @()
    }
}
