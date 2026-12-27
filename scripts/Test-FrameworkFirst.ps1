#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Checks that a pull request that changes code names, in a "Framework first:" line of its text, what was checked before new code was written, the repository included.

.DESCRIPTION
The flags, each with a value: --base <commit>, --head <commit>, --body <text> or --body-file <file>, --author <login>, --root <dir>.
The environment variables PR_BODY, PR_AUTHOR and PR_CHECK_ROOT (the repository, the current directory when omitted) stand in for a flag that is not given.
The paths that count as code are the globs of frameworkFirst.code in scripts/checks.json of the repository, or the default of the configuration without that key.
The changed files are those of git diff <base>...<head>. The head defaults to HEAD, and the base to the merge base with origin/main, or with the local main in a repository without a remote.
A pull request of dependabot[bot] and of a bot that scripts/checks.json exempts is not checked.
Exit code 0 without a finding, 1 with findings, 2 when the check itself failed.
docs/000-handbook/010-working-rules.md (framework first) owns the rule.
docs/500-operations/010-text-checks.md#the-checks-of-the-pull-request-text describes the check.

.PARAMETER ArgumentList
The flags and their values.

.EXAMPLE
pwsh scripts/Test-FrameworkFirst.ps1 --body-file body.md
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
Import-Module (Join-Path $PSScriptRoot 'FrameworkFirstCheck.psm1') -Force
[int]$code = Write-PullRequestCheckResult -Result (Invoke-FrameworkFirstCheck -ArgumentList $ArgumentList)
exit $code
