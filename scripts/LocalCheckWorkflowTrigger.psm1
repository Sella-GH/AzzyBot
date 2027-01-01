# The events that start a workflow, and the check that each automatic one is allowed.
# docs/500-operations/030-local-check.md#the-project-module describes the list of the allowed events, and docs/000-handbook/340-workflows.md owns the rule in a repository on GitHub.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Every workflow may start by hand or from another workflow
$script:AlwaysAllowed = @('workflow_dispatch', 'workflow_call')

function Get-WorkflowFile
{
    <#
    .SYNOPSIS
    The workflow files of a repository, none when it has no .github/workflows.
    #>
    [OutputType([System.IO.FileInfo[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    return [System.IO.FileInfo[]]@(
        Get-ChildItem -LiteralPath (Join-Path $Root '.github/workflows') -File -ErrorAction Ignore |
            Where-Object { $_.Extension -in '.yml', '.yaml' })
}

function Get-WorkflowTrigger
{
    <#
    .SYNOPSIS
    The names of the events in the on: key of a workflow file.
    .DESCRIPTION
    An on: key throws when it has no event or a form that this function does not read, such as a list in brackets that goes on in the next line, because an event could hide in it.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $lines = @(Get-Content -LiteralPath $Path)
    for ($i = 0; $i -lt $lines.Count; $i++)
    {
        if ($lines[$i] -notmatch '^["'']?on["'']?\s*:\s*(.*)\z')
        {
            continue
        }
        $inline = ($Matches[1] -replace '(^|\s)#.*$', '').Trim()
        if ($inline)
        {
            $listed = ($inline -replace '^\[(.*)\]\z', '$1') -split ','
            $names = @(@(foreach ($name in $listed) { $name.Trim().Trim('"', "'") }) | Where-Object { $_ })
            if ($names.Count -eq 0 -or @($names | Where-Object { $_ -notmatch '^[A-Za-z_]+\z' }).Count -gt 0)
            {
                throw [System.IO.InvalidDataException]::new("The events of the on key of $Path could not be read: $inline")
            }
            return $names
        }
        $triggers = [System.Collections.Generic.List[string]]::new()
        $indent = -1
        $isList = $false
        for ($j = $i + 1; $j -lt $lines.Count; $j++)
        {
            $line = $lines[$j]
            if ($line -match '^\s*(#.*)?\z')
            {
                continue
            }
            # YAML also lets the list of the on key itself start in the first column
            if ($line -match '^(?!-(?:\s|\z))\S')
            {
                break
            }
            $depth = $line.Length - $line.TrimStart().Length
            if ($indent -lt 0)
            {
                $indent = $depth
            }
            if ($depth -gt $indent)
            {
                continue
            }
            # YAML lets the list of a key start at the indent of the key itself, as in "schedule:" with "- cron:" below it
            $isListItem = $line -match '^\s*-(\s|\z)'
            if ($triggers.Count -gt 0 -and $isListItem -and -not $isList)
            {
                continue
            }
            $isList = $isListItem
            if ($line -notmatch '^\s*(?:-\s*)?["'']?([A-Za-z_]+)["'']?\s*(?::|(?:#.*)?$)')
            {
                throw [System.IO.InvalidDataException]::new("The events of the on key of $Path could not be read: $($line.Trim())")
            }
            $triggers.Add($Matches[1])
        }
        if ($triggers.Count -eq 0)
        {
            throw [System.IO.InvalidDataException]::new("No event could be read from the on key of $Path.")
        }
        return @($triggers)
    }
    return @()
}

function Get-WorkflowTriggerProblem
{
    <#
    .SYNOPSIS
    One line for each event that starts a workflow without being allowed, and for each workflow whose events cannot be read.
    .DESCRIPTION
    Allowed is a hashtable from the file name of a workflow to the events that may start it, next to workflow_dispatch and workflow_call.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.IO.FileInfo[]]$WorkflowFiles,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Allowed
    )

    $problems = foreach ($workflow in $WorkflowFiles)
    {
        $events = $script:AlwaysAllowed + @($Allowed[$workflow.Name] | Where-Object { $_ })
        try
        {
            $triggers = Get-WorkflowTrigger -Path $workflow.FullName
        }
        catch [System.IO.InvalidDataException]
        {
            # The line of the finding says what a person has to look at, and the other workflows are still read
            "$($workflow.Name): no event could be read from on:"
            continue
        }
        $triggers | Where-Object { $_ -notin $events } | ForEach-Object { "$($workflow.Name): $_ is not allowed" }
    }

    return [string[]]@($problems)
}

Export-ModuleMember -Function Get-WorkflowFile, Get-WorkflowTrigger, Get-WorkflowTriggerProblem
