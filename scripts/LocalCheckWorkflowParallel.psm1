# The rule parallel of the workflow form: the steps that run in the background and those that wait for them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')

$script:ParallelKey = @('background', 'wait', 'wait-all', 'cancel', 'parallel')

function Get-StepValue
{
    <#
    .SYNOPSIS
    The values of a key of a step, one for a text and one for each item of a list.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry
    )

    if ($WorkflowEntry.Kind -cin 'Scalar', 'Block')
    {
        return $WorkflowEntry.Value
    }
    foreach ($item in Get-WorkflowChild -Document $Document -Path $WorkflowEntry.Path)
    {
        $item.Value
    }
}

function Get-StepKeyProblem
{
    <#
    .SYNOPSIS
    What is wrong with a key of a step that runs steps side by side, or nothing.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        # The ids of the earlier steps of the job that run in the background
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.HashSet[string]]$Background
    )

    switch -CaseSensitive ($WorkflowEntry.Key)
    {
        'parallel'
        {
            if (@(Get-WorkflowChild -Document $Document -Path $WorkflowEntry.Parent).Count -gt 1)
            {
                'a step with parallel: takes no other key. Write the keys at the steps of the group'
            }
            if (@(Get-WorkflowChild -Document $Document -Path $WorkflowEntry.Path).Count -eq 0)
            {
                'parallel: has no steps'
            }
        }
        'background'
        {
            if ($WorkflowEntry.Value -cnotin 'true', 'false')
            {
                'background: takes true or false'
            }
        }
        'wait-all'
        {
            if ($WorkflowEntry.Value -cnotin '', 'true' -or
                @(Get-WorkflowChild -Document $Document -Path $WorkflowEntry.Path).Count -gt 0)
            {
                'wait-all: takes true or nothing'
            }
        }
        { $_ -ceq 'wait' -or $_ -ceq 'cancel' }
        {
            $ids = @(Get-StepValue -Document $Document -WorkflowEntry $WorkflowEntry)
            if ($_ -ceq 'cancel' -and $WorkflowEntry.Kind -cne 'Scalar')
            {
                'cancel: takes one id'
            }
            elseif ($ids.Count -eq 0)
            {
                "${_}: names no step. Write the id of an earlier step with background: true"
            }
            else
            {
                foreach ($id in $ids | Where-Object { -not $Background.Contains($_) })
                {
                    "${_}: $id names no earlier step of this job with background: true"
                }
            }
        }
    }
}

function Get-WorkflowParallelFinding
{
    <#
    .SYNOPSIS
    The findings of the rule parallel.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    # The steps of a group belong to the job of the group
    $jobs = @{}
    foreach ($step in Get-WorkflowStep -Document $Document)
    {
        $job = $step.Parent -replace '/[0-9]+/parallel\z', ''
        if (-not $jobs.ContainsKey($job))
        {
            $jobs[$job] = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        }
        $background = $jobs[$job]
        foreach ($entry in Get-WorkflowChild -Document $Document -Path $step.Path)
        {
            if ($entry.Key -cnotin $script:ParallelKey)
            {
                continue
            }
            $problems = if (-not $Document.IsWorkflow)
            {
                "GitHub does not allow $($entry.Key): in an action. Run the steps one after the other, or in the workflow"
            }
            else
            {
                Get-StepKeyProblem -Document $Document -WorkflowEntry $entry -Background $background
            }
            foreach ($problem in $problems)
            {
                New-WorkflowFinding -Rule 'parallel' -Message $problem -WorkflowEntry $entry
            }
        }
        $condition = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/if"
        if ($condition)
        {
            foreach ($key in 'wait', 'wait-all', 'cancel')
            {
                if (Get-WorkflowEntry -Document $Document -Path "$($step.Path)/$key")
                {
                    $message = "GitHub does not allow if: at a step with ${key}:, which always runs. Remove the condition"
                    New-WorkflowFinding -Rule 'parallel' -Message $message -WorkflowEntry $condition
                }
            }
        }
        $id = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/id"
        $runs = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/background"
        if ($id -and $runs -and $runs.Value -ceq 'true')
        {
            $null = $background.Add($id.Value)
        }
    }
}

Export-ModuleMember -Function Get-WorkflowParallelFinding
