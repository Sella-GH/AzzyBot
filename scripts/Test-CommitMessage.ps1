#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Checks a commit before it is made: no AI attribution in its message, and the documents that cover a staged file.

.DESCRIPTION
.githooks/commit-msg runs it.
Exit code 0 without a finding, 1 with findings, 2 when the check itself failed.
docs/500-operations/050-hooks.md#the-commit-msg-hook describes it.

.PARAMETER MessageFile
The file with the commit message, which Git gives to the hook.

.PARAMETER Path
The repository, the current directory by default.

.PARAMETER MessageOnly
Checks the message and no document, for a merge, a cherry-pick and a revert.

.EXAMPLE
pwsh scripts/Test-CommitMessage.ps1 -MessageFile .git/COMMIT_EDITMSG
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory)]
    [string]$MessageFile,

    [string]$Path = (Get-Location).ProviderPath,

    [switch]$MessageOnly
)

# This stands first because the runtime reads the limit once, when the process runs its first pattern.
# A pattern that a text from outside keeps busy for longer then ends with an error, so the run fails and never passes.
[System.AppContext]::SetData('REGEX_DEFAULT_MATCH_TIMEOUT', [timespan]::FromSeconds(1))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try
{
    Import-Module (Join-Path $PSScriptRoot 'CommitMessageCheck.psm1') -Force
    $messagePath = (Resolve-Path -LiteralPath $MessageFile).ProviderPath
    $problems = @(Get-CommitMessageProblem -Root $Path -MessageFile $messagePath -MessageOnly:$MessageOnly)
}
catch
{
    # Whatever failed, the check could not run, which has an exit code of its own
    [Console]::Error.WriteLine("Test-CommitMessage: failed: $($_.Exception.Message)")
    exit 2
}

Write-Output $problems
[int]$code = $problems.Count -gt 0 ? 1 : 0
exit $code
