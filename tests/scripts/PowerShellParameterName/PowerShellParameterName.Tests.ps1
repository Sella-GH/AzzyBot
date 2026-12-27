#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellParameterName'

    function script:Get-Declaration
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string[]]$Code, [string]$Path = 'scripts/sample.psm1')

        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput(($Code -join "`n"), [ref]$tokens, [ref]$errors)
        return Get-PowerShellParameterDeclaration -ScriptBlockAst $ast -Path $Path
    }
}

Describe 'Get-PowerShellParameterDeclaration' {
    It 'gives the name, the type, the file and the line of a parameter' {
        $found = @(
            Get-Declaration 'function Get-A', '{', '    param(', '        [Parameter(Mandatory)]',
            '        [int]$Count', '    )', '}'
        )
        $found | Should-BeCollection -Count 1 -ErrorAction Stop
        $found[0].Name | Should-BeString 'Count' -CaseSensitive
        $found[0].Type | Should-BeString 'System.Int32' -CaseSensitive
        $found[0].Written | Should-BeString '[int]' -CaseSensitive
        $found[0].File | Should-BeString 'scripts/sample.psm1' -CaseSensitive
        $found[0].Line | Should-Be 5
    }

    It 'takes <First> and <Second> for one type' -ForEach @(
        @{ First = 'int'; Second = 'System.Int32' }
        @{ First = 'switch'; Second = 'System.Management.Automation.SwitchParameter' }
        @{ First = 'System.Collections.Generic.List[string]'; Second = 'System.Collections.Generic.List[System.String]' }
    ) {
        $found = @(Get-Declaration "function Get-A([$First]`$A) { }", "function Get-B([$Second]`$A) { }")
        @($found.Type | Sort-Object -Unique) | Should-BeCollection -Count 1
    }

    It 'compares a type that is not loaded by what the file writes' {
        (Get-Declaration 'function Get-A([No.Such.Type]$A) { }').Type | Should-BeString 'No.Such.Type' -CaseSensitive
    }

    It 'takes <Case>' -ForEach @(
        @{ Case = 'a parameter behind the name'; Path = 'scripts/a.psm1'; Code = 'function Get-A([string]$A) { }' }
        @{ Case = 'a parameter of a started script'; Path = 'scripts/a.ps1'; Code = 'param([string]$A)' }
        @{ Case = 'a function inside a function'; Path = 'scripts/a.psm1'; Code = 'function Get-A { function Get-B([string]$A) { } }' }
    ) {
        @(Get-Declaration $Code $Path) | Should-BeCollection -Count 1
    }

    It 'leaves out <Case>' -ForEach @(
        @{ Case = 'the parameter of a script block'; Path = 'scripts/a.ps1'; Code = '$a = { param([string]$node) }' }
        @{ Case = 'a parameter without a type'; Path = 'scripts/a.psm1'; Code = 'function Get-A($A) { }' }
        @{ Case = 'a folder named tests'; Path = 'tests/scripts/a.psm1'; Code = 'function Get-A([string]$A) { }' }
        @{ Case = 'a folder below one named tests'; Path = 'a/tests/b/c.ps1'; Code = 'param([string]$A)' }
        @{ Case = 'what a function suppresses'; Path = 'scripts/a.psm1'; Code = 'function Get-A { [Diagnostics.CodeAnalysis.SuppressMessageAttribute(''UseOneParameterType'', ''A'', Justification = ''a sample'')] param([string]$A) }' }
        @{
            Case = 'what a script suppresses for a function in it'
            Path = 'scripts/a.ps1'
            Code = '[Diagnostics.CodeAnalysis.SuppressMessageAttribute(''UseOneParameterType'', '''', Justification = ''a sample'')]',
            'param()', 'function Get-A([string]$A) { }'
        }
    ) {
        @(Get-Declaration $Code $Path) | Should-BeCollection -Count 0
    }

    It 'keeps a parameter that a suppression of <Case> does not name' -ForEach @(
        @{ Case = 'another parameter'; Rule = 'UseOneParameterType'; Name = 'B' }
        @{ Case = 'another rule'; Rule = 'UseParameterType'; Name = 'A' }
    ) {
        $code = "function Get-A { [Diagnostics.CodeAnalysis.SuppressMessageAttribute('$Rule', '$Name', Justification = 'a sample')] param([string]`$A) }"
        @(Get-Declaration $code) | Should-BeCollection -Count 1
    }
}

Describe 'Find-UseOneParameterTypeFinding' {
    It 'reports each place whose type is not the most common one, and names one place of each type' {
        $found = @(Find-UseOneParameterTypeFinding -Declaration @(
                Get-Declaration 'function Get-A([string]$Path) { }' 'scripts/a.psm1'
                Get-Declaration 'function Get-B([string]$path) { }' 'scripts/b.psm1'
                Get-Declaration 'function Get-C([string[]]$Path) { }' 'scripts/c.psm1'
                Get-Declaration 'function Get-D([int]$Path) { }' 'scripts/d.psm1'
            ))
        $found.File | Should-BeCollection @('scripts/c.psm1', 'scripts/d.psm1')
        $found.Line | Should-BeCollection @(1, 1)
        $found[0].Message | Should-BeLikeString '-Path has more than one type: `[string`] in scripts/a.psm1:1, *'
        $found[0].Message | Should-BeLikeString '*`[int`] in scripts/d.psm1:1*'
        $found[0].Message | Should-BeLikeString '*`[string`[`]`] in scripts/c.psm1:1*'
    }

    It 'reports every place where no type is the most common one' {
        $found = @(Find-UseOneParameterTypeFinding -Declaration @(
                Get-Declaration 'function Get-A([string]$Path) { }' 'scripts/a.psm1'
                Get-Declaration 'function Get-B([int]$Path) { }' 'scripts/b.psm1'
            ))
        $found.File | Should-BeCollection @('scripts/a.psm1', 'scripts/b.psm1')
    }

    It 'allows one type for each name' {
        $declaration = @(Get-Declaration 'function Get-A([int]$Count, [string]$Path) { }', 'function Get-B([System.Int32]$Count) { }')
        @(Find-UseOneParameterTypeFinding -Declaration $declaration) | Should-BeCollection -Count 0
    }

    It 'allows a repository without a parameter' {
        @(Find-UseOneParameterTypeFinding -Declaration @()) | Should-BeCollection -Count 0
    }
}
