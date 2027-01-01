# Our own rules of PSScriptAnalyzer, which scripts/Test-PowerShell.ps1 passes to it. docs/500-operations/020-powershell-check.md#our-own-rules lists them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleCall.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleFlow.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleModule.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleOperator.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleOutput.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleParameter.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleProgram.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleScript.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleTest.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleText.psm1')

# The rule X is the function Find-XFinding of one of the imported modules
$script:Rules = @(
    'AvoidCommaReturn'
    'AvoidConsoleOutput'
    'AvoidEnvironmentMethod'
    'AvoidErrorSign'
    'AvoidLineContinuation'
    'AvoidLooseLoopControl'
    'AvoidNestedAssignment'
    'AvoidOutNull'
    'AvoidOwnType'
    'AvoidPipedList'
    'AvoidPipelineChain'
    'AvoidReadHost'
    'AvoidShortObjectType'
    'AvoidSkipCertificateCheck'
    'AvoidTextMethod'
    'AvoidTypographicQuote'
    'UseCatchType'
    'UseCmdletBinding'
    'UseExportList'
    'UseIntegerExitCode'
    'UseJsonDepth'
    'UseLiteralPath'
    'UseNamedError'
    'UseNamedParameter'
    'UseNativeErrorAction'
    'UseNonInteractive'
    'UseOperatorBrackets'
    'UseOutputsHelp'
    'UseOutputType'
    'UseParameterType'
    'UseRequiredVersion'
    'UseScriptHelp'
    'UseShortLine'
    'UseStrictMode'
    'UseStrictPattern'
    'UseWebTimeout'
)

# The analyser takes several times as long for one exported function for each rule, so this one calls them all
function Measure-PowerShellRule
{
    <#
    .SYNOPSIS
    The findings of our own rules in a file.
    #>
    [CmdletBinding()]
    [OutputType('Microsoft.Windows.PowerShell.ScriptAnalyzer.Generic.DiagnosticRecord')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'The rule takes only the type itself, which fails to import where the analyser is not loaded (2026-12-25).')]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.ScriptBlockAst]$ScriptBlockAst
    )

    # The analyser also passes each script block inside a file, and the file holds them all
    if ($null -ne $ScriptBlockAst.Parent)
    {
        return
    }

    $context = Get-PowerShellRuleContext -ScriptBlockAst $ScriptBlockAst
    foreach ($rule in $script:Rules)
    {
        try
        {
            $findings = @(& "Find-${rule}Finding" -Context $context)
        }
        catch
        {
            throw [System.InvalidOperationException]::new(
                "Rule $rule failed on $($context.Path): $($_.Exception.Message)", $_.Exception)
        }
        foreach ($finding in $findings)
        {
            [Microsoft.Windows.PowerShell.ScriptAnalyzer.Generic.DiagnosticRecord]@{
                RuleName = $rule
                Message = $finding.Message
                Extent = $finding.Extent
                Severity = 'Warning'
            }
        }
    }
}

Export-ModuleMember -Function Measure-PowerShellRule
