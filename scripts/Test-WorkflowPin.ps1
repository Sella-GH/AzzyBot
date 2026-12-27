#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Asks GitHub about every pinned action of a repository: whether its version is right and whether an advisory names it.

.DESCRIPTION
The step Workflow pins of the local check asks only about the pins that a change brings. This script asks about all of them.
It needs gh with a login, or the token of a run in GH_TOKEN.
The exceptions are in workflowPins.advisories of scripts/checks.json, and one that no pin needs any more is a finding too.
Exit code 0 means no finding, 1 means findings, and 2 that the check could not run.

.PARAMETER Path
The root of the repository to check. The root of the repository that holds the script when omitted.

.EXAMPLE
./scripts/Test-WorkflowPin.ps1
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Path = (Join-Path $PSScriptRoot '..')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'WorkflowPin.psm1')

try
{
    $root = (Resolve-Path -LiteralPath $Path).ProviderPath
    $pins = @(Get-WorkflowPin -Root $root)
    $accepted = (Get-CheckConfiguration -Root $root).WorkflowPins.Advisories
    $problems = @(Get-WorkflowPinProblem -Root $root -WorkflowPin $pins -Accepted $accepted -Complete)
}
catch
{
    # Whatever failed, the check could not run, which has an exit code of its own
    [System.Console]::Error.WriteLine("Workflow pins could not be checked: $($_.Exception.Message)")
    exit 2
}

if ($problems.Count -gt 0)
{
    Write-Output $problems
    Write-Output "Workflow pins failed: $($problems.Count) findings in $($pins.Count) pins."
    exit 1
}
Write-Output "Workflow pins passed: $($pins.Count) pins."
exit 0
