#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Lists the open and the lately closed issues of a repository that have no issue type.

.DESCRIPTION
Reads every page of the open issues and of the issues closed within ClosedDays days with gh api, so gh needs a login or GH_TOKEN.
Pull requests are left out.
Prints number, state, title and address of each issue without a type.
Exit code 0 when there is none, 1 when there is one, and 2 when the search itself failed, for example because a request failed.
docs/000-handbook/020-issues-and-labels.md holds the rule.

.PARAMETER Repository
The repository as owner/name, by default the one of the checkout in the current location.

.PARAMETER ClosedDays
How many days back closed issues are read, 30 by default.
0 leaves closed issues out.

.EXAMPLE
pwsh scripts/Find-UntypedIssue.ps1
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Repository = '',

    [ValidateRange(0, 36500)]
    [int]$ClosedDays = 30
)

# This stands first because the runtime reads the limit once, when the process runs its first pattern.
# A pattern that a text from outside keeps busy for longer then ends with an error, so the run fails and never passes.
[System.AppContext]::SetData('REGEX_DEFAULT_MATCH_TIMEOUT', [timespan]::FromSeconds(1))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'UntypedIssue.psm1')

try
{
    $result = Get-UntypedIssue -Repository $Repository -ClosedDays $ClosedDays -Path (Get-Location).ProviderPath
}
catch
{
    # Whatever failed, the search is not complete, which has an exit code of its own
    [System.Console]::Error.WriteLine("untyped-issue: the search failed: $($_.Exception.Message)")
    exit 2
}

foreach ($issue in $result.Issue)
{
    Write-Output "#$($issue.Number) ($($issue.State)): $($issue.Title) ($($issue.Url))"
}
if ($result.Issue.Count -gt 0)
{
    Write-Output "untyped-issue: $($result.Issue.Count) without a type in $($result.Repository). Set one with: gh issue edit <number> --type <type>"
    exit 1
}
$closed = if ($ClosedDays -gt 0) { " and every issue closed in the last $ClosedDays days" } else { '' }
Write-Output "untyped-issue: OK, every open issue$closed of $($result.Repository) has a type."
exit 0
