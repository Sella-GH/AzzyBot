#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Checks that a pull request reviews the documents that cover what it changes, and gives a changed document a new review date.

.DESCRIPTION
The flags, each with a value: --base <commit>, --head <commit>, --body <text> or --body-file <file>, --author <login>, --root <dir>.
The environment variables PR_BODY, PR_AUTHOR and PR_CHECK_ROOT (the repository, the current directory when omitted) stand in for a flag that is not given.
The switch --pending, for a run before the pull request has a text, prints the findings and does not fail for them.
Without --head the working tree counts, and the base defaults to the merge base with origin/main, or with the local main in a repository without a remote.
A pull request of dependabot[bot] and of a bot that scripts/checks.json exempts is not checked.
Exit code 0 without a finding, 1 with findings, 2 when the check itself failed.
docs/000-handbook/030-documentation.md owns the rule.

.PARAMETER ArgumentList
The flags and their values.

.EXAMPLE
pwsh scripts/Test-DocumentationCoverage.ps1 --pending

.EXAMPLE
pwsh scripts/Test-DocumentationCoverage.ps1 --base origin/main --head HEAD --body-file body.md
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(ValueFromRemainingArguments)]
    [string[]]$ArgumentList = @()
)

# This stands first because the runtime reads the limit once, when the process runs its first pattern.
# A pattern that a text from outside keeps busy for longer then ends with an error, so the run fails and never passes.
[System.AppContext]::SetData('REGEX_DEFAULT_MATCH_TIMEOUT', [timespan]::FromSeconds(1))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PullRequestCheck.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'DocsCoverageCheck.psm1') -Force
[int]$code = Write-PullRequestCheckResult -Result (Invoke-DocumentationCoverageCheck -ArgumentList $ArgumentList)
exit $code
