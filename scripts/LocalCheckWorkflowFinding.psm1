# What a rule of the workflow form reports: the place, the rule and the message.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function New-WorkflowFinding
{
    <#
    .SYNOPSIS
    A place that breaks a rule of the workflow form.
    .DESCRIPTION
    It stands at the line of the entry, or at another line of its value.
    Without an entry it stands at the given line.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Index, Rule, Message and Key.
    Key is the index of the line of the key whose value holds the finding, or -1.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSUseShouldProcessForStateChangingFunctions', '', Justification = 'It only returns an object (2026-12-25).')]
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Rule,

        [Parameter(Mandatory)]
        [string]$Message,

        [AllowNull()]
        [pscustomobject]$WorkflowEntry,

        [int]$Index = -1
    )

    $line = if ($Index -ge 0) { $Index } elseif ($WorkflowEntry) { $WorkflowEntry.Index } else { 0 }

    return [pscustomobject]@{
        Index = $line
        Rule = $Rule
        Message = $Message
        Key = if ($WorkflowEntry -and $line -ne $WorkflowEntry.Index) { $WorkflowEntry.Index } else { -1 }
    }
}

function New-WorkflowUnreadFinding
{
    <#
    .SYNOPSIS
    The finding of the rule form for a step or a job that no rule can read.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSUseShouldProcessForStateChangingFunctions', '', Justification = 'It only returns an object (2026-12-25).')]
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [int]$Index
    )

    $message = 'the check cannot read a step or a job in braces or brackets. Write each key on a line of its own'

    return New-WorkflowFinding -Rule 'form' -Message $message -Index $Index
}

Export-ModuleMember -Function New-WorkflowFinding, New-WorkflowUnreadFinding
