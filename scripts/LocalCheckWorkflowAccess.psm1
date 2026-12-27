# The rules of the workflow form about what a job may do: the permissions of the token and the stored secrets.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowExpression.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')

function Get-WriteEntry
{
    <#
    .SYNOPSIS
    The entries that give a write permission in the permissions at a path.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, the entries of Read-WorkflowDocument.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $permissions = Get-WorkflowEntry -Document $Document -Path $Path
    if (-not $permissions)
    {
        return
    }
    @($permissions) + @(Get-WorkflowChild -Document $Document -Path $Path) |
        Where-Object { $_.Value -cmatch '^write(?:-all)?\z' }
}

function Get-PermissionName
{
    <#
    .SYNOPSIS
    The permission of an entry of Get-WriteEntry, as it stands in the file.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry
    )

    return $WorkflowEntry.Key -ceq 'permissions' ? $WorkflowEntry.Value : "$($WorkflowEntry.Key): $($WorkflowEntry.Value)"
}

function Get-PermissionFinding
{
    <#
    .SYNOPSIS
    The findings of the rules permissions, write and reason of a workflow.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    foreach ($entry in Get-WriteEntry -Document $Document -Path 'permissions')
    {
        $message = "the workflow gives every job $(Get-PermissionName -WorkflowEntry $entry). Grant it in the permissions of the job that needs it"
        New-WorkflowFinding -Rule 'write' -Message $message -WorkflowEntry $entry
    }
    $top = Get-WorkflowEntry -Document $Document -Path 'permissions'
    foreach ($job in Get-WorkflowJob -Document $Document)
    {
        if (-not $top -and -not (Get-WorkflowEntry -Document $Document -Path "$($job.Path)/permissions"))
        {
            $message = "neither the workflow nor the job $($job.Key) says its permissions, so the token gets those of the repository"
            New-WorkflowFinding -Rule 'permissions' -Message $message -WorkflowEntry $job
        }
        foreach ($entry in Get-WriteEntry -Document $Document -Path "$($job.Path)/permissions")
        {
            $comment = ''
            $null = $Document.Comment.TryGetValue($entry.Index, [ref]$comment)
            # A waiver says why a rule does not hold, and not what the job does with the permission
            if (-not ("$comment" -replace '(?:^|#)\s*workflow-form:.*$', '').Trim())
            {
                $message = "$(Get-PermissionName -WorkflowEntry $entry) has no comment. Say on this line what the job does with it"
                New-WorkflowFinding -Rule 'reason' -Message $message -WorkflowEntry $entry
            }
        }
    }
}

function Get-SecretFinding
{
    <#
    .SYNOPSIS
    The findings of the rules secrets and environment.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    # The stored secrets of each job, by the path of the job
    $read = @{}
    foreach ($entry in $Document.Entry)
    {
        if ($entry.Key -ceq 'secrets' -and -not $entry.InFlow -and $entry.Value -ceq 'inherit')
        {
            $message = 'secrets: inherit hides which secrets the called workflow gets. Pass each one by its name'
            New-WorkflowFinding -Rule 'secrets' -Message $message -WorkflowEntry $entry
        }
        if (-not $Document.IsWorkflow -or $entry.Path -cnotmatch '^(?:env|jobs/[^/]+)/')
        {
            continue
        }
        $condition = $entry.Key -ceq 'if'
        if ($entry.Value.IndexOf('secrets', [System.StringComparison]::OrdinalIgnoreCase) -lt 0)
        {
            continue
        }
        foreach ($expression in Get-WorkflowExpression -WorkflowEntry $entry -Condition:$condition)
        {
            foreach ($secret in Get-WorkflowSecretRead -Body $expression.Body)
            {
                if ($entry.Path -cmatch '^env/')
                {
                    $message = "$secret in the env at the top reaches every job. " +
                    'Give it to the step that needs it, in a job with an environment'
                    $at = @{ WorkflowEntry = $entry; Index = $expression.Index }
                    New-WorkflowFinding -Rule 'environment' -Message $message @at
                    continue
                }
                $job = $entry.Path.Split('/')[0..1] -join '/'
                if (-not $read.ContainsKey($job))
                {
                    $read[$job] = $secret
                }
            }
        }
    }

    foreach ($job in Get-WorkflowJob -Document $Document)
    {
        # A job that calls a workflow has no runner and cannot have an environment
        if ($read.ContainsKey($job.Path) -and
            (Get-WorkflowEntry -Document $Document -Path "$($job.Path)/runs-on") -and
            -not (Get-WorkflowEntry -Document $Document -Path "$($job.Path)/environment"))
        {
            $secret = $read[$job.Path]
            $message = "the job $($job.Key) reads $secret without an environment, so a run of any branch gets it. " +
            'Add environment: and store the secret there'
            New-WorkflowFinding -Rule 'environment' -Message $message -WorkflowEntry $job
        }
    }
}

function Get-WorkflowAccessFinding
{
    <#
    .SYNOPSIS
    The findings of the rules permissions, write, reason, secrets and environment.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    if ($Document.IsWorkflow)
    {
        Get-PermissionFinding -Document $Document
    }
    Get-SecretFinding -Document $Document
}

Export-ModuleMember -Function Get-WorkflowAccessFinding
