#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Checks the prose of the files that a change touches for American spelling.

.DESCRIPTION
Reports, one line per finding as path:line: british-spelling: message, every American word of the list in scripts/british-spelling.json.
It reads prose only: Markdown and plain text without code, the comments of code, the strings of C#, the messages of PowerShell scripts and Git hooks, and the texts that people read in views, components, string resources and message files of British English.
An identifier keeps its spelling, so code, paths, addresses and names are left out.
Each file that differs from the base is read as a whole.
The section spelling of scripts/checks.json excludes files and allows words, and a comment "conventions-check: allow british-spelling - <reason>" on the line or the line above silences one line.
Exit code 0 for no findings, 1 for findings, 2 for a usage or git error.
docs/500-operations/010-text-checks.md describes what it reads and how a text gets an exception.

.PARAMETER Path
A checkout of a repository. The current directory when omitted.

.PARAMETER Base
A commit or a ref. The files are those that differ in the working tree, staged or not, from the merge base of Base and HEAD, and those that are untracked and not ignored. When omitted, origin/main, or the local main in a repository without a remote.

.PARAMETER All
Checks every tracked file and every untracked one that is not ignored: for an audit.

.EXAMPLE
pwsh scripts/Test-BritishSpelling.ps1

.EXAMPLE
pwsh scripts/Test-BritishSpelling.ps1 -All
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Path = (Get-Location).Path,

    [string]$Base = '',

    [switch]$All
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try
{
    Import-Module (Join-Path $PSScriptRoot 'BritishSpellingCheck.psm1') -Force
    $result = Invoke-SpellingCheck -Path $Path -Base $Base -All:$All
}
catch
{
    # Whatever failed, the check could not run, which has an exit code of its own
    [Console]::Error.WriteLine("British spelling check failed: $($_.Exception.Message)")
    exit 2
}

foreach ($finding in $result.Findings)
{
    Write-Output (Format-SpellingFinding -Finding $finding)
}

$count = @($result.Findings).Count
if ($count -eq 0)
{
    Write-Output "British spelling check passed: no findings in $($result.FileCount) files."
    exit 0
}

Write-Output "British spelling check: $count finding(s) in $($result.FileCount) files."
exit 1
