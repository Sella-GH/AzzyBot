# The rules of the workflow form about a run as a whole: the events that start it, the groups in which it waits and its time limit.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')

function Get-ConcurrencyGroup
{
    <#
    .SYNOPSIS
    The concurrency settings of a workflow and of its jobs.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Entry, the key concurrency, and Group, Cancel and Queue, the entries of its keys.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $paths = @('concurrency') + @(foreach ($job in Get-WorkflowJob -Document $Document) { "$($job.Path)/concurrency" })
    foreach ($path in $paths)
    {
        $entry = Get-WorkflowEntry -Document $Document -Path $path
        if (-not $entry)
        {
            continue
        }
        [pscustomobject]@{
            Entry = $entry
            # The short form concurrency: name is the group
            Group = $entry.Kind -cin 'Scalar', 'Block' ? $entry : (Get-WorkflowEntry -Document $Document -Path "$path/group")
            Cancel = Get-WorkflowEntry -Document $Document -Path "$path/cancel-in-progress"
            Queue = Get-WorkflowEntry -Document $Document -Path "$path/queue"
        }
    }
}

function Get-QueueFinding
{
    <#
    .SYNOPSIS
    The findings of the rule queue.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    foreach ($setting in Get-ConcurrencyGroup -Document $Document)
    {
        $cancel = $setting.Cancel ? $setting.Cancel.Value : 'false'
        if ($setting.Queue)
        {
            $queue = $setting.Queue.Value
            if ($queue -cnotin 'max', 'single')
            {
                $message = "queue: $queue is no value. Write max or single"
                New-WorkflowFinding -Rule 'queue' -Message $message -WorkflowEntry $setting.Queue
            }
            elseif ($queue -ceq 'max' -and $cancel -eq 'true')
            {
                $message = 'queue: max keeps the waiting runs, which cancel-in-progress: true cancels. Write cancel-in-progress: false'
                New-WorkflowFinding -Rule 'queue' -Message $message -WorkflowEntry $setting.Queue
            }
        }
        elseif ($cancel -eq 'false')
        {
            $message = 'a run that waits in this group is dropped when the next one comes. ' +
            'Write queue: max for a run that publishes a version, or queue: single for one that puts the newest state online'
            New-WorkflowFinding -Rule 'queue' -Message $message -WorkflowEntry $setting.Entry
        }
    }
}

function Test-CronMinuteZero
{
    <#
    .SYNOPSIS
    Whether the minute field of a cron expression includes the minute 0.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Schedule
    )

    $minute = @($Schedule.Trim() -split '\s+')[0]
    foreach ($part in $minute.Split(','))
    {
        # A range and a step start at their first value, and * starts at 0
        if ($part -cmatch '^(?:\*|0+(?![0-9]))(?:[-/].*)?\z')
        {
            return $true
        }
    }

    return $false
}

function Get-WorkflowGroupFinding
{
    <#
    .SYNOPSIS
    The findings of the rule group, for a group whose name a workflow before this one has.
    .DESCRIPTION
    Seen holds the file of each group name of the workflows that were read, and gets those of this one.
    A group that contains github.workflow differs by itself and is left out.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [System.Collections.Generic.Dictionary[string, string]]$Seen
    )

    if (-not $Document.IsWorkflow)
    {
        return
    }
    $own = @{}
    foreach ($setting in Get-ConcurrencyGroup -Document $Document)
    {
        if (-not $setting.Group -or -not $setting.Group.Value -or
            $setting.Group.Value.IndexOf('github.workflow', [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
        {
            continue
        }
        $name = [regex]::Replace($setting.Group.Value, '\$\{\{.*?\}\}', { $args[0].Value -replace '\s', '' })
        $first = $null
        if ($Seen.TryGetValue($name, [ref]$first))
        {
            $message = "$first has a group of this name, so a run of one waits for or cancels a run of the other. " +
            'Give each workflow a group of its own'
            New-WorkflowFinding -Rule 'group' -Message $message -WorkflowEntry $setting.Group
        }
        else
        {
            $own[$name] = $Document.Path
        }
    }
    # Two jobs of one workflow may share a group on purpose, so the names are added at the end
    foreach ($name in $own.Keys)
    {
        $null = $Seen.TryAdd($name, $own[$name])
    }
}

function Get-WorkflowRunFinding
{
    <#
    .SYNOPSIS
    The findings of the rules concurrency, queue, timeout, event and schedule.
    .DESCRIPTION
    A workflow that others can call needs no concurrency group, because the group of its caller holds and a second one could cancel it.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    if (-not $Document.IsWorkflow)
    {
        return
    }
    $events = @(Get-WorkflowEvent -Document $Document)
    if (-not (Get-WorkflowEntry -Document $Document -Path 'concurrency') -and
        @($events | Where-Object Name -CEQ 'workflow_call').Count -eq 0)
    {
        $message = 'the workflow has no concurrency group, so an outdated run goes on beside the new one'
        New-WorkflowFinding -Rule 'concurrency' -Message $message -Index 0
    }
    Get-QueueFinding -Document $Document
    foreach ($job in Get-WorkflowJob -Document $Document)
    {
        # A job that calls a workflow cannot have a time limit
        if ((Get-WorkflowEntry -Document $Document -Path "$($job.Path)/runs-on") -and
            -not (Get-WorkflowEntry -Document $Document -Path "$($job.Path)/timeout-minutes"))
        {
            $message = "the job $($job.Key) has no timeout-minutes, so a stuck run goes on for six hours"
            New-WorkflowFinding -Rule 'timeout' -Message $message -WorkflowEntry $job
        }
    }
    foreach ($start in $events | Where-Object Name -CIn 'pull_request_target', 'workflow_run')
    {
        $message = "$($start.Name) runs with the secrets of the repository on what a stranger can send. " +
        'Start on pull_request, or call the workflow from the one that ran before'
        New-WorkflowFinding -Rule 'event' -Message $message -WorkflowEntry $start.Entry
    }
    foreach ($item in Get-WorkflowChild -Document $Document -Path 'on/schedule')
    {
        $cron = Get-WorkflowEntry -Document $Document -Path "$($item.Path)/cron"
        if ($cron -and (Test-CronMinuteZero -Schedule $cron.Value))
        {
            $message = "the schedule '$($cron.Value)' runs at minute 0, when GitHub delays or drops scheduled runs. " +
            'Write a minute from 1 to 59'
            New-WorkflowFinding -Rule 'schedule' -Message $message -WorkflowEntry $cron
        }
    }
}

Export-ModuleMember -Function Get-WorkflowRunFinding, Get-WorkflowGroupFinding
