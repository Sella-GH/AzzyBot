#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleContext'

    function script:Get-Context
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Code, [string]$Path)

        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($Code, $Path, [ref]$tokens, [ref]$errors)
        return Get-PowerShellRuleContext -ScriptBlockAst $ast
    }
}

Describe 'Get-PowerShellRuleKind' {
    It 'takes <Path> for <Expected>' -ForEach @(
        @{ Path = 'scripts/A.psm1'; Expected = 'Module' }
        @{ Path = 'tests/scripts/A/A.psm1'; Expected = 'Module' }
        @{ Path = 'scripts/Test-A.ps1'; Expected = 'Script' }
        @{ Path = 'testsuite/A.ps1'; Expected = 'Script' }
        @{ Path = 'tests/A.ps1'; Expected = 'Other' }
        @{ Path = 'tests/scripts/TestHelpers.ps1'; Expected = 'Other' }
        @{ Path = 'tests/scripts/A/A.Tests.ps1'; Expected = 'Test' }
        @{ Path = 'scripts/A.Tests.ps1'; Expected = 'Test' }
        @{ Path = 'PSScriptAnalyzerSettings.psd1'; Expected = 'Other' }
    ) {
        Get-PowerShellRuleKind -Path (Join-Path $TestDrive $Path) | Should-BeString $Expected
    }

    It 'counts only the folders inside the repository' {
        $repository = New-Repository 'kind'
        $inside = Join-Path $TestDrive "tests/$(Split-Path -Leaf $repository)"
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $inside)
        Move-Item -LiteralPath $repository -Destination $inside
        Get-PowerShellRuleKind -Path (Join-Path $inside 'scripts/A.ps1') | Should-BeString 'Script'
        Get-PowerShellRuleKind -Path (Join-Path $inside 'tests/A.ps1') | Should-BeString 'Other'
    }

    It 'takes an empty path, such as of a text in an editor, for Other' {
        Get-PowerShellRuleKind -Path '' | Should-BeString 'Other'
    }
}

Describe 'Test-PowerShellRuleTestFile' {
    It 'gives <Expected> for <Path>' -ForEach @(
        @{ Path = 'tests/scripts/A/A.Tests.ps1'; Expected = $true }
        @{ Path = 'scripts/A.Tests.ps1'; Expected = $true }
        @{ Path = 'tests/scripts/TestHelpers.ps1'; Expected = $true }
        @{ Path = 'tests/A.psm1'; Expected = $true }
        @{ Path = 'scripts/Test-A.ps1'; Expected = $false }
        @{ Path = 'testsuite/A.ps1'; Expected = $false }
    ) {
        Test-PowerShellRuleTestFile -Path (Join-Path $TestDrive $Path) | Should-Be $Expected
    }
}

Describe 'Get-PowerShellRuleContext' {
    It 'holds the text, the tokens and the nodes by the name of their type' {
        $context = Get-Context "# one`nWrite-Output 'a'" (Join-Path $TestDrive 'A.psm1')
        $context.Kind | Should-BeString 'Module'
        $context.Text | Should-BeString "# one`nWrite-Output 'a'" -CaseSensitive
        @($context.Token | Where-Object { $_.Kind -eq 'Comment' }) | Should-BeCollection -Count 1
        @(Get-PowerShellRuleNode -Context $context -Type CommandAst) | Should-BeCollection -Count 1
        @(Get-PowerShellRuleNode -Context $context -Type ClassAst, StringConstantExpressionAst) |
            Should-BeCollection -Count 2
    }
}

Describe 'Get-PowerShellRuleExtent' {
    It 'gives the place of one character, with its offsets' {
        $context = Get-Context "`$a = 1`r`n`$b = 'xyz'" (Join-Path $TestDrive 'A.ps1')
        $extent = Get-PowerShellRuleExtent -Context $context -Offset 15
        $extent.StartOffset | Should-Be 15
        $extent.EndOffset | Should-Be 16
        $extent.StartLineNumber | Should-Be 2
        $extent.StartColumnNumber | Should-Be 8
    }
}

Describe 'Get-PowerShellRuleDeclaredParameter' {
    It 'gives the parameters of <Case>' -ForEach @(
        @{ Case = 'a list behind the name'; Code = 'function Get-A($One, $Two) { }'; Expected = 2 }
        @{ Case = 'a param block'; Code = 'function Get-A { param($One) }'; Expected = 1 }
        @{ Case = 'a function without any'; Code = 'function Get-A { }'; Expected = 0 }
    ) {
        $definition = (Get-Context $Code (Join-Path $TestDrive 'A.psm1')).Node['FunctionDefinitionAst'][0]
        @(Get-PowerShellRuleDeclaredParameter -FunctionDefinition $definition) | Should-BeCollection -Count $Expected
    }
}

Describe 'Get-PowerShellRuleAttribute' {
    It 'finds an attribute that is written <Case>' -ForEach @(
        @{ Case = 'short'; Attribute = '[CmdletBinding()]' }
        @{ Case = 'in full'; Attribute = '[System.Management.Automation.CmdletBindingAttribute()]' }
    ) {
        $block = (Get-Context "$Attribute`nparam()" (Join-Path $TestDrive 'A.ps1')).Ast.ParamBlock
        @(Get-PowerShellRuleAttribute -ParamBlock $block -Name CmdletBinding) | Should-BeCollection -Count 1
        @(Get-PowerShellRuleAttribute -ParamBlock $block -Name Binding) | Should-BeCollection -Count 0
    }

    It 'finds nothing without a param block' {
        @(Get-PowerShellRuleAttribute -ParamBlock $null -Name CmdletBinding) | Should-BeCollection -Count 0
    }
}
