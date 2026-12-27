#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleParameter'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-UseCmdletBindingFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a function with parameters behind its name'; Name = 'scripts/a.psm1'; Code = 'function Get-A([string]$Name) { }' }
        @{ Case = 'a function with a param block alone'; Name = 'scripts/a.psm1'; Code = 'function Get-A { param([string]$Name) }' }
        @{ Case = 'a function of a test'; Name = 'tests/a.Tests.ps1'; Code = 'function script:Get-A { param([string]$Name) }' }
        @{ Case = 'a script with a param block'; Name = 'scripts/a.ps1'; Code = 'param([switch]$Fix)' }
        @{ Case = 'a script with an empty param block'; Name = 'scripts/a.ps1'; Code = 'param()' }
    ) {
        @(Find-Sample 'UseCmdletBinding' $Code $Name) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a function with the attribute'; Name = 'scripts/a.psm1'; Code = 'function Get-A { [CmdletBinding()] param([string]$Name) }' }
        @{ Case = 'the attribute in full'; Name = 'scripts/a.psm1'; Code = 'function Get-A { [System.Management.Automation.CmdletBindingAttribute()] param([string]$Name) }' }
        @{ Case = 'a function without parameters'; Name = 'scripts/a.psm1'; Code = 'function Get-A { param() }' }
        @{ Case = 'a script block'; Name = 'scripts/a.psm1'; Code = '$a = { param($node) $node }' }
        @{ Case = 'a method of a class'; Name = 'scripts/a.psm1'; Code = 'class A { [void] B([string]$c) { } }' }
        @{ Case = 'the param block of a test'; Name = 'tests/a.Tests.ps1'; Code = 'param([string]$Name)' }
    ) {
        @(Find-Sample 'UseCmdletBinding' $Code $Name) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseParameterTypeFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a parameter behind the name'; Name = 'scripts/a.psm1'; Code = 'function Get-A($Name) { }' }
        @{ Case = 'a parameter with an attribute alone'; Name = 'scripts/a.psm1'; Code = 'function Get-A { param([Parameter(Mandatory)]$Name) }' }
        @{ Case = 'a parameter of a test'; Name = 'tests/a.Tests.ps1'; Code = 'function script:Get-A { param([string]$One, $Two) }' }
        @{ Case = 'a parameter of a script'; Name = 'scripts/a.ps1'; Code = 'param($Name)' }
    ) {
        @(Find-Sample 'UseParameterType' $Code $Name) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a type'; Name = 'scripts/a.psm1'; Code = 'function Get-A { param([Parameter(Mandatory)][object]$Name) }' }
        @{ Case = 'a script block'; Name = 'scripts/a.ps1'; Code = '$a = { param($node) $node }' }
        @{ Case = 'the param block of a test'; Name = 'tests/a.Tests.ps1'; Code = 'param($Name)' }
    ) {
        @(Find-Sample 'UseParameterType' $Code $Name) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseNamedParameterFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a script without the argument'; Code = '[CmdletBinding()]', 'param([string]$Name)' }
        @{ Case = 'a script that switches it on'; Code = '[CmdletBinding(PositionalBinding = $true)]', 'param([string]$Name)' }
        @{ Case = 'a script without the attribute'; Code = 'param([string]$Name)' }
    ) {
        @(Find-Sample 'UseNamedParameter' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'the argument'; Name = 'scripts/a.ps1'; Code = '[CmdletBinding(PositionalBinding = $false)]', 'param([Parameter(Position = 0)][string]$Name)' }
        @{ Case = 'a script without parameters'; Name = 'scripts/a.ps1'; Code = '[CmdletBinding()]', 'param()' }
        @{ Case = 'a function'; Name = 'scripts/a.psm1'; Code = 'function Get-A { [CmdletBinding()] param([string]$Name) }' }
        @{ Case = 'a test'; Name = 'tests/a.Tests.ps1'; Code = 'param([string]$Name)' }
    ) {
        @(Find-Sample 'UseNamedParameter' $Code $Name) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseOutputTypeFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a return with a value'; Code = 'function Get-A { return 1 }' }
        @{ Case = 'a return of what a command returns'; Code = 'function Get-A { return Get-B }' }
        @{ Case = 'a variable'; Code = 'function Get-A { $a }' }
        @{ Case = 'a text'; Code = 'function Get-A { "a $b" }' }
        @{ Case = 'a list'; Code = 'function Get-A { 1, 2 }' }
        @{ Case = 'a hashtable'; Code = 'function Get-A { @{ a = 1 } }' }
        @{ Case = 'a cast'; Code = 'function Get-A { [pscustomobject]@{ a = 1 } }' }
        @{ Case = 'an operator'; Code = 'function Get-A { $a + $b }' }
        @{ Case = 'a value in a branch'; Code = 'function Get-A { if ($a) { ''b'' } }' }
        @{ Case = 'a value in a loop'; Code = 'function Get-A { foreach ($a in $b) { $a } }' }
        @{ Case = 'a value in a catch'; Code = 'function Get-A { try { Get-B } catch { $false } }' }
        @{ Case = 'a value in a switch'; Code = 'function Get-A { switch ($a) { 1 { ''b'' } } }' }
        @{ Case = 'a function of a test'; Code = 'function script:Get-A { return 1 }' }
        @{ Case = 'only the inner of two functions'; Code = 'function Get-A { function Get-B { 1 } }' }
    ) {
        @(Find-Sample 'UseOutputType' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a stated type'; Code = 'function Get-A { [OutputType([int])] param() return 1 }' }
        @{ Case = 'a stated void'; Code = 'function Get-A { [OutputType([void])] param() $a }' }
        @{ Case = 'a return without a value'; Code = 'function Get-A { return }' }
        @{ Case = 'an assignment'; Code = 'function Get-A { $a = 1 }' }
        @{ Case = 'a value that a branch assigns'; Code = 'function Get-A { $a = if ($b) { ''c'' } else { ''d'' } }' }
        @{ Case = 'a value that brackets take'; Code = 'function Get-A { $a = @(foreach ($b in $c) { $b }) }' }
        @{ Case = 'a condition'; Code = 'function Get-A { if ($a) { } while ($b) { } }' }
        @{ Case = 'a member'; Code = 'function Get-A { $a.Name }' }
        @{ Case = 'a method call'; Code = 'function Get-A { $a.Add(1) }' }
        @{ Case = 'a command'; Code = 'function Get-A { Get-B }' }
        @{ Case = 'a value that goes into a command'; Code = 'function Get-A { $a | Set-B }' }
        @{ Case = 'a cast to void'; Code = 'function Get-A { [void]$a.Add(1) }' }
        @{ Case = 'an increment'; Code = 'function Get-A { $a++ }' }
        @{ Case = 'a redirected value'; Code = 'function Get-A { $a > $b }' }
        @{ Case = 'a return in a script block'; Code = 'function Get-A { Invoke-B { return 1 } }' }
        @{ Case = 'a value outside a function'; Code = '$a', 'return 1' }
    ) {
        @(Find-Sample 'UseOutputType' $Code) | Should-BeCollection -Count 0
    }
}
