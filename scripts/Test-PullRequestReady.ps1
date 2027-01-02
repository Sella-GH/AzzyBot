#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Says whether a pull request on GitHub is ready to merge, and why not.

.DESCRIPTION
Judges the head commit: the pull request is open, no draft and without a merge conflict, each check run and commit status passed,
the status local-check is there, and the Codex review of the head is done without an open finding.
No finding of any review of the pull request is open either: each one is marked as resolved on GitHub, also one for an older commit.
A pull request that a bot opened needs no Codex review, and a repository where no workflow starts for a pull request needs no check run.
It only reads, with gh api, so gh needs a login or GH_TOKEN.
Prints one line for each reason, and the head commit, which gh pr merge takes with --match-head-commit.
Exit code 0 when it is ready, 1 when it is not, and 2 when the check itself failed, for example because a request failed.
docs/000-handbook/060-code-review.md holds the rule.

.PARAMETER PullRequestNumber
The number of the pull request, which -PullRequest names too.

.PARAMETER Repository
The repository as owner/name, by default the one of the checkout in the current location.

.PARAMETER Wait
Reads again every 30 seconds while each open reason is one that waiting can remove, such as a running check or review.

.PARAMETER TimeoutMinutes
How long -Wait waits, 15 minutes by default.

.PARAMETER WithoutCheckRuns
Asks for no check run, for a pull request that every workflow leaves out, for example by its paths.
A check run that is there still has to pass.

.PARAMETER WithoutCodex
Asks for no Codex review.
A finding that is there still has to be resolved.

.PARAMETER WithoutLocalCheck
Asks for no commit status local-check.
A status that is there still has to pass.

.EXAMPLE
pwsh scripts/Test-PullRequestReady.ps1 -PullRequest <number> -Wait

.EXAMPLE
pwsh scripts/Test-PullRequestReady.ps1 -PullRequest <number> -Repository <owner>/<name> -WithoutCodex -WithoutLocalCheck
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Alias('PullRequest')]
    [ValidateRange(0, 2147483647)]
    [int]$PullRequestNumber = 0,

    [string]$Repository = '',

    [switch]$Wait,

    [ValidateRange(1, 1440)]
    [int]$TimeoutMinutes = 15,

    [switch]$WithoutCheckRuns,

    [switch]$WithoutCodex,

    [switch]$WithoutLocalCheck
)

# This stands first because the runtime reads the limit once, when the process runs its first pattern.
# A pattern that a text from outside keeps busy for longer then ends with an error, so the run fails and never passes.
[System.AppContext]::SetData('REGEX_DEFAULT_MATCH_TIMEOUT', [timespan]::FromSeconds(1))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GhCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'PullRequestReady.psm1')

try
{
    # No mandatory parameter, which would ask for the number instead of ending with the code of a failed check
    if ($PullRequestNumber -eq 0)
    {
        throw 'Name the pull request with -PullRequest <number>.'
    }
    if (-not (Find-Gh))
    {
        throw 'gh is not installed.'
    }
    $path = (Get-Location).ProviderPath
    $name = Get-GhRepository -Path $path -Repository $Repository
    $read = @{
        Repository = $name
        PullRequestNumber = $PullRequestNumber
        Path = $path
        WithoutCheckRuns = $WithoutCheckRuns
        WithoutCodex = $WithoutCodex
        WithoutLocalCheck = $WithoutLocalCheck
    }
    $result = if ($Wait)
    {
        Wait-PullRequestReadiness @read -TimeoutMinutes $TimeoutMinutes
    }
    else
    {
        Get-PullRequestReadiness @read
    }
}
catch
{
    # Whatever failed, nothing is known about the pull request, which has an exit code of its own
    [System.Console]::Error.WriteLine("pull-request-ready: the check failed: $($_.Exception.Message)")
    exit 2
}

$reasons = @($result.Reason)
foreach ($reason in $reasons)
{
    Write-Output "pull-request-ready: $($reason.Text)"
}
if ($reasons.Count -gt 0)
{
    Write-Output "pull-request-ready: NOT READY, $name#$PullRequestNumber at head $($result.Head)"
    exit 1
}
Write-Output "pull-request-ready: READY, $name#$PullRequestNumber at head $($result.Head)"
exit 0
