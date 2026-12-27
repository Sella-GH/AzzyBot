# The rule cache of the workflow form: each job that uses a cache says what it may do with it, and a run that publishes uses none.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')

$script:Mode = @('read', 'write', 'write-only', 'none')
# No stranger can start a run with one of these events
$script:TrustedEvent = @(
    'push', 'schedule', 'workflow_dispatch', 'repository_dispatch', 'release', 'create', 'workflow_call')
$script:CachingAction = [regex]::new(
    '^(?:actions/cache(?:/restore|/save)?|github/codeql-action/(?:init|analyze)|docker/setup-buildx-action)@',
    'IgnoreCase, CultureInvariant')

function Get-CacheUse
{
    <#
    .SYNOPSIS
    What in the steps below a path uses a cache, or nothing.
    .DESCRIPTION
    An own action is read too, and the actions that it uses.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Root,

        # The own actions that were read on the way here, so that two that use each other end the search
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.HashSet[string]]$ReadAction
    )

    $below = "^$([regex]::Escape($Path))/steps/"
    foreach ($step in Get-WorkflowStep -Document $Document | Where-Object Path -CMatch $below)
    {
        $uses = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/uses"
        $reference = $uses ? $uses.Value : ''
        if ($script:CachingAction.IsMatch($reference))
        {
            return $reference.Split('@')[0]
        }
        foreach ($name in 'cache', 'cache-from', 'cache-to')
        {
            $value = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/with/$name"
            if ($value -and $value.Value -and -not ($name -ceq 'cache' -and $value.Value -eq 'false'))
            {
                return "the input $name"
            }
        }
        if ($reference -cnotmatch '^[.$]/' -or -not $ReadAction.Add($reference.Substring(2)))
        {
            continue
        }
        foreach ($file in 'action.yml', 'action.yaml')
        {
            $action = [System.IO.Path]::Combine($Root, $reference.Substring(2), $file)
            if ([System.IO.File]::Exists($action))
            {
                $lines = [System.IO.File]::ReadAllLines($action)
                $content = Read-WorkflowDocument -Lines $lines -Path $reference.Substring(2)
                $use = Get-CacheUse -Document $content -Path 'runs' -Root $Root -ReadAction $ReadAction
                if ($use)
                {
                    return "$use in $reference"
                }
            }
        }
    }
}

function Get-CacheModeProblem
{
    <#
    .SYNOPSIS
    What is wrong with the value of a cache-mode, or nothing.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Mode,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$EventName,

        [switch]$Publishes
    )

    if ($Mode -cnotin $script:Mode)
    {
        "cache-mode: $Mode is no value. Write read, write, write-only or none"
    }
    elseif ($Mode -ceq 'none')
    {
        return
    }
    elseif ($Publishes)
    {
        'this workflow publishes, and a cache can hold what another run put into it. Write cache-mode: none'
    }
    elseif ('workflow_call' -cin $EventName)
    {
        'a called workflow that asks for more of the cache than its caller gives stops the whole run. Write none, or leave the key out'
    }
    else
    {
        $stranger = @($EventName | Where-Object { $_ -cnotin $script:TrustedEvent })
        if ($Mode -cmatch '^write' -and $stranger.Count -gt 0)
        {
            "a stranger can cause $($stranger[0]), and what such a run writes into the cache reaches later runs. Write cache-mode: read"
        }
    }
}

function Get-WorkflowCacheFinding
{
    <#
    .SYNOPSIS
    The findings of the rule cache.
    .DESCRIPTION
    Publish holds the file names of the workflows that publish or deploy.
    A called workflow needs no cache-mode, because that of its caller holds.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [string]$Root,

        [AllowEmptyCollection()]
        [string[]]$Publish = @()
    )

    if (-not $Document.IsWorkflow)
    {
        return
    }
    $publishes = [System.IO.Path]::GetFileName($Document.Path) -cin $Publish
    $events = [string[]]@(Get-WorkflowEvent -Document $Document | ForEach-Object Name)
    $top = Get-WorkflowEntry -Document $Document -Path 'cache-mode'
    $jobs = @(Get-WorkflowJob -Document $Document)
    $modes = @($top) + @(foreach ($job in $jobs) { Get-WorkflowEntry -Document $Document -Path "$($job.Path)/cache-mode" })
    foreach ($mode in $modes | Where-Object { $null -ne $_ })
    {
        Get-CacheModeProblem -Mode $mode.Value -EventName $events -Publishes:$publishes |
            ForEach-Object { New-WorkflowFinding -Rule 'cache' -Message $_ -WorkflowEntry $mode }
    }
    if ($publishes)
    {
        if (-not $top)
        {
            $message = 'this workflow publishes, and a cache can hold what another run put into it. Add cache-mode: none at the top'
            New-WorkflowFinding -Rule 'cache' -Message $message -Index 0
        }
        return
    }
    if ($top -or 'workflow_call' -cin $events)
    {
        return
    }
    foreach ($job in $jobs)
    {
        if (Get-WorkflowEntry -Document $Document -Path "$($job.Path)/cache-mode")
        {
            continue
        }
        $read = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        $use = Get-CacheUse -Document $Document -Path $job.Path -Root $Root -ReadAction $read
        if ($use)
        {
            $message = "the job $($job.Key) uses a cache with $use and says no cache-mode. " +
            'Write cache-mode: read, write, write-only or none at the job or at the top'
            New-WorkflowFinding -Rule 'cache' -Message $message -WorkflowEntry $job
        }
    }
}

function Get-WorkflowPublishProblem
{
    <#
    .SYNOPSIS
    One line for each name in Publish that no workflow has, so that a renamed file does not lose its rule.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Paths,

        [AllowEmptyCollection()]
        [string[]]$Publish = @()
    )

    foreach ($name in $Publish | Where-Object { ".github/workflows/$_" -cnotin $Paths })
    {
        "scripts/LocalCheckProject.psm1:1: cache: Publish names $name, and no workflow has this file name. Write the name of the file"
    }
}

Export-ModuleMember -Function Get-WorkflowCacheFinding, Get-WorkflowPublishProblem
