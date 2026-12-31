#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Checks the lines that a change adds or modifies against the handbook rules that the compiler and the other checks cannot see.

.DESCRIPTION
Reports, one line per finding as path:line: rule-id: message:
a comment that records a plan step (plan-rationale),
a semicolon in the text that a person reads, that is the message of an exception, of a [LoggerMessage] and of a diagnostic of the analysers, the messages of PowerShell scripts and hooks, the texts of the English language files, and the unreleased section of CHANGELOG.md (user-text-semicolon),
a semicolon in a comment or in the Justification of a [SuppressMessage] (comment-semicolon),
a rule that .editorconfig turns off without a reason (editorconfig-reason),
a section of .editorconfig for every file that changes the line endings or the indent of scripts, hooks and Dockerfiles (editorconfig-override),
and an em dash or an en dash in a text file that is not Markdown, except in the Russian, Ukrainian and Chinese message files (dash).
The optional rules of scripts/checks.json add: no <remarks> (xml-remarks), no <param> that only restates its name (xml-param-restates), sentence case for the labels of English interface text (sentence-case) and a link at the first mention of a file in Markdown (link-first-mention).
Skips build output.
Only changed lines are reported, though a rule may read the whole file for its context.
A comment "conventions-check: allow <rule-id> - <reason>" on the line or the line above silences one rule for that line, and a waiver without a reason is a finding (waiver-reason).
Exit code 0 for no findings, 1 for findings, 2 for a usage or git error.
docs/500-operations/010-text-checks.md#the-conventions-check describes every rule and the configuration.

.PARAMETER Path
A checkout of a repository. The current directory when omitted.

.PARAMETER Base
A commit or a ref. The changed lines are those added or modified in the working tree, staged or not, against the merge base of Base and HEAD, and a file that is untracked and not ignored counts as added whole. When omitted, origin/main, or the local main in a repository without a remote.

.PARAMETER Staged
Checks the lines staged in the index against HEAD instead, from the index content: for the pre-commit hook.

.PARAMETER File
Limits the check to these files, repository-relative or absolute.

.PARAMETER All
Checks every line of the tracked and untracked files (of -File when given) and ignores the diff: for an audit.

.EXAMPLE
pwsh scripts/Test-Conventions.ps1

.EXAMPLE
pwsh scripts/Test-Conventions.ps1 -File src/Example.Library/Foo.cs,CHANGELOG.md

.EXAMPLE
pwsh scripts/Test-Conventions.ps1 -All
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Path = (Get-Location).Path,

    [string]$Base = '',

    [switch]$Staged,

    [string[]]$File = @(),

    [switch]$All
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try
{
    Import-Module (Join-Path $PSScriptRoot 'ConventionCheck.psm1') -Force
    $result = Invoke-ConventionCheck -Path $Path -Base $Base -Staged:$Staged -File $File -All:$All
}
catch
{
    # Whatever failed, the check could not run, which has an exit code of its own
    [Console]::Error.WriteLine("Convention check failed: $($_.Exception.Message)")
    exit 2
}

foreach ($finding in $result.Findings)
{
    Write-Output (Format-ConventionFinding -Finding $finding)
}

$count = @($result.Findings).Count
if ($count -eq 0)
{
    Write-Output "Convention check passed: no findings in $($result.FileCount) files."
    exit 0
}

Write-Output "Convention check: $count finding(s) in $($result.FileCount) files."
exit 1
