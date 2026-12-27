# What the tests of our own rules of PSScriptAnalyzer share. Dot-source it in the BeforeAll of a test file, after TestHelpers.ps1 and the module under test.
# It runs a rule on a sample without the analyser. Pester runs only *.Tests.ps1, so this file is not a test.

Import-ScriptModule 'PowerShellRuleContext'

function script:Find-Sample
{
    <#
    .SYNOPSIS
    The findings of one rule in the lines of a sample, which is read as the file with the name.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Rule, [string[]]$Code, [string]$Name = 'scripts/sample.ps1')

    $tokens = $null
    $errors = $null
    $file = Join-Path $TestDrive $Name
    $ast = [System.Management.Automation.Language.Parser]::ParseInput(
        ($Code -join "`n"), $file, [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0)
    {
        throw "The sample does not parse: $($errors[0].Message)"
    }

    return & "Find-${Rule}Finding" -Context (Get-PowerShellRuleContext -ScriptBlockAst $ast)
}
