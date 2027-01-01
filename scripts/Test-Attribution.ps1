#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Checks the commits, the title and the text of a pull request for AI attribution: an AI tool as the author or the committer of a commit, in a Co-Authored-By trailer or in a "Generated with" line.

.DESCRIPTION
The flags, each with a value: --base <commit>, --head <commit>, --title <text>, --body <text> or --body-file <file>, --author <login>, --root <dir>.
The environment variables PR_TITLE, PR_BODY, PR_AUTHOR and PR_CHECK_ROOT (the repository, the current directory when omitted) stand in for a flag that is not given.
The commits are those reachable from the head and not from the base. The head defaults to HEAD, and the base to the merge base with origin/main, or with the local main in a repository without a remote.
A pull request of dependabot[bot] and of a bot that scripts/checks.json exempts is not checked.
Exit code 0 without a finding, 1 with findings, 2 when the check itself failed.
docs/000-handbook/040-commits-and-prs.md#attribution owns the rule.
docs/500-operations/010-text-checks.md#the-checks-of-the-pull-request-text describes the check.

.PARAMETER ArgumentList
The flags and their values.

.EXAMPLE
pwsh scripts/Test-Attribution.ps1 --title 'Add the export of a report' --body-file body.md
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
Import-Module (Join-Path $PSScriptRoot 'AttributionCheck.psm1') -Force
[int]$code = Write-PullRequestCheckResult -Result (Invoke-AttributionCheck -ArgumentList $ArgumentList)
exit $code
