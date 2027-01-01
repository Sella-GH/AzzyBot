# The form that every workflow and action has: it runs the rules of each subject over a file and applies the waivers.
# docs/500-operations/110-form-of-a-workflow.md describes the check and its waiver, and docs/000-handbook/340-workflows.md owns the rules in a repository on GitHub.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowAccess.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowCache.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowParallel.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowRun.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowScript.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowShape.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowShell.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowUses.psm1')

$script:Waiver = [regex]::new('#\s*workflow-form:\s*allow-(?<rule>[a-z]+)\s+-\s+\S', 'CultureInvariant')

function Test-WorkflowWaiver
{
    <#
    .SYNOPSIS
    Whether a comment waives a finding.
    .DESCRIPTION
    It stands on the line of the finding or the line above, for a finding in a value of several lines also on the line of its key or above that one, and for concurrency anywhere in the file.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [pscustomobject]$Finding
    )

    $near = if ($Finding.Rule -ceq 'concurrency')
    {
        $Lines
    }
    else
    {
        foreach ($index in $Finding.Index, $Finding.Key | Where-Object { $_ -ge 0 -and $_ -lt $Lines.Count })
        {
            $Lines[[math]::Max(0, $index - 1)..$index]
        }
    }
    foreach ($line in $near)
    {
        foreach ($match in $script:Waiver.Matches($line))
        {
            if ($match.Groups['rule'].Value -ceq $Finding.Rule)
            {
                return $true
            }
        }
    }

    return $false
}

function Get-WorkflowFormProblem
{
    <#
    .SYNOPSIS
    One line for each place where a workflow or an action of the repository has not the required form, as file:line: rule: message.
    .DESCRIPTION
    Every file is checked for the rules of its steps, and a workflow also for its head and its jobs.
    Paths are those of all workflows and actions, because two rules compare the files with each other.
    Repository is the own one as owner/name.
    A pin on a commit of it needs no version, because its own history explains the commit.
    Publish holds the file names of the workflows that publish or deploy, which may use no cache.
    A comment # workflow-form: allow-<rule> - <reason> waives the rule on its line and the line below, and for concurrency in the whole file.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Paths,

        [string]$Repository = '',

        [AllowEmptyCollection()]
        [string[]]$Publish = @()
    )

    # ReadAllLines does not know the current location of PowerShell
    $Root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Root)
    $groups = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $problems = foreach ($file in $Paths)
    {
        $lines = [System.IO.File]::ReadAllLines([System.IO.Path]::Combine($Root, $file))
        $document = Read-WorkflowDocument -Lines $lines -Path $file
        $findings = @(
            Get-WorkflowShapeFinding -Document $document
            Get-WorkflowUsesFinding -Document $document -Repository $Repository
            Get-WorkflowAccessFinding -Document $document
            Get-WorkflowRunFinding -Document $document
            Get-WorkflowGroupFinding -Document $document -Seen $groups
            Get-WorkflowScriptFinding -Document $document
            Get-WorkflowShellFinding -Document $document
            Get-WorkflowParallelFinding -Document $document
            Get-WorkflowCacheFinding -Document $document -Root $Root -Publish $Publish
        )
        # Two places of one line can give the same finding
        $reported = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($finding in $findings | Sort-Object -Stable Index)
        {
            if (-not (Test-WorkflowWaiver -Lines $lines -Finding $finding))
            {
                $problem = "${file}:$($finding.Index + 1): $($finding.Rule): $($finding.Message)"
                if ($reported.Add($problem))
                {
                    $problem
                }
            }
        }
    }

    return [string[]]@(@($problems) + @(Get-WorkflowPublishProblem -Paths $Paths -Publish $Publish))
}

Export-ModuleMember -Function Get-WorkflowFormProblem
