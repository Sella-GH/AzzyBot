# The rules of the workflow form about how a file is written: what the check can read, and a name for each workflow, action and job.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')

function Get-WorkflowShapeFinding
{
    <#
    .SYNOPSIS
    The findings of the rules form and name.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    foreach ($index in $Document.Unread)
    {
        $message = 'the check cannot read this line. Write each key on a line of its own, with its value behind it or below it'
        New-WorkflowFinding -Rule 'form' -Message $message -Index $index
    }
    foreach ($entry in $Document.Entry)
    {
        $isStepList = Test-WorkflowStepList -Path $entry.Path
        $isJob = $entry.Path -ceq 'jobs' -or ($Document.IsWorkflow -and $entry.Parent -ceq 'jobs')
        # What stands in braces itself is part of a place that is reported already
        if ($entry.Kind -ceq 'Flow' -and -not $entry.InFlow -and
            (($isStepList -and $entry.Value -cmatch '^\[') -or ($isJob -and $entry.Value -cmatch '^\{')))
        {
            New-WorkflowUnreadFinding -Index $entry.Index
        }
    }

    $kind = $Document.IsWorkflow ? 'workflow' : 'action'
    $name = Get-WorkflowEntry -Document $Document -Path 'name'
    if (-not $name -or -not $name.Value)
    {
        New-WorkflowFinding -Rule 'name' -Message "the $kind has no name, so GitHub shows its path. Add name:" -Index 0
    }
    foreach ($job in Get-WorkflowJob -Document $Document)
    {
        $name = Get-WorkflowEntry -Document $Document -Path "$($job.Path)/name"
        if (-not $name -or -not $name.Value)
        {
            $message = "the job $($job.Key) has no name, so GitHub shows its key and the values of its matrix. Add name:"
            New-WorkflowFinding -Rule 'name' -Message $message -WorkflowEntry $job
        }
    }
}

Export-ModuleMember -Function Get-WorkflowShapeFinding
