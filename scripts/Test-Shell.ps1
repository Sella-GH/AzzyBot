#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Checks and formats the shell scripts of a repository with shfmt and two rules of our own.

.DESCRIPTION
Reads every tracked or untracked, not ignored *.sh file and every file of .githooks/, always all of them.
It leaves out the files of shell.exclude in scripts/checks.json of that repository, which another tool writes.
shfmt decides the form, with two spaces for each level. A file that differs is a finding, printed with its diff, and so is a file that does not parse.
With -Fix shfmt rewrites the files that differ instead.
The rules of ShellScriptRule.psm1, which stands beside this script, then read each file that parses: no echo, and no code behind column 120.
A test, which is a file below a folder tests, has no limit for its lines: it holds many long texts and names, and breaking them makes no test clearer.
A finding is printed as path:line: [rule] message.
Exit code 0 means no finding, also for a repository without a shell script, 1 means findings, and 2 that the check could not run.
The version of shfmt is its pin in scripts/tool-pins.json, and it is downloaded when it is missing.

.PARAMETER Fix
Rewrite the files that differ from the form of shfmt, instead of reporting them.

.PARAMETER Path
The root of the repository to check, whose scripts/checks.json is used. The root of the repository that holds the script when omitted.

.EXAMPLE
./scripts/Test-Shell.ps1

.EXAMPLE
./scripts/Test-Shell.ps1 -Fix
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$Fix,

    [string]$Path = (Join-Path $PSScriptRoot '..')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTools.psm1')
Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')
Import-Module (Join-Path $PSScriptRoot 'ProcessRunner.psm1')
Import-Module (Join-Path $PSScriptRoot 'ShellScriptRule.psm1')

function Get-FirstChangedLine
{
    <#
    .SYNOPSIS
    The number of the first line that a unified diff changes.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Diff
    )

    $line = 0
    foreach ($text in $Diff -split "`n")
    {
        if ($text -cmatch '^@@ -(?<start>[0-9]+)')
        {
            $line = [int]$Matches['start']
        }
        elseif ($line -gt 0)
        {
            if ($text -cmatch '^[-+]') { return $line }
            $line++
        }
    }

    return 1
}

try
{
    $root = (Resolve-Path -LiteralPath $Path).ProviderPath
    $setting = (Get-CheckConfiguration -Root $root).Shell
    $excluded = [regex[]]@(New-PathGlobMatcher -Globs $setting.Exclude -DotSegment)
    $listing = @('ls-files', '--cached', '--others', '--exclude-standard', '*.sh', '.githooks/*')
    $files = @(Invoke-Git -Path $root -ArgumentList $listing -UnquotedPaths |
            Where-Object {
                (Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf) -and
                -not (Test-PathGlob -Matcher $excluded -Path $_)
            } | Sort-Object -Culture 'en-US' -CaseSensitive -Unique)
    if ($files.Count -eq 0)
    {
        Write-Output 'Shell form check passed: no shell script.'
        exit 0
    }

    $shfmt = Install-PinnedTool -Name shfmt
    $form = @('-i', '2', '-ci', '-sr', '-bn')
    $mode = if ($Fix) { @('-w', '-l') } else { @('-d') }
    $total = 0
    $failed = 0
    foreach ($file in $files)
    {
        $run = Invoke-Process -FilePath $shfmt -ArgumentList ($form + $mode + @('--', $file)) -WorkingDirectory $root
        $broken = [regex]::Match($run.Error, "(?m)^$([regex]::Escape($file)):(?<line>[0-9]+):[0-9]+: (?<message>[^\r\n]*)")
        if ($broken.Success)
        {
            Write-Output "${file}:$($broken.Groups['line'].Value): [syntax] $($broken.Groups['message'].Value)"
            $total++
            $failed++
            continue
        }
        # With -d the exit code 1 and a diff say that the file differs
        $differs = -not $Fix -and $run.ExitCode -eq 1 -and $run.Output -ne ''
        if ($run.ExitCode -ne 0 -and -not $differs)
        {
            throw "shfmt failed on $file with exit code $($run.ExitCode): $($run.Error.Trim())"
        }

        $count = 0
        if ($differs)
        {
            $count++
            Write-Output "${file}:$(Get-FirstChangedLine -Diff $run.Output): [format] shfmt formats this file differently. Run scripts/Test-Shell.ps1 -Fix."
            Write-Output $run.Output.TrimEnd()
        }
        elseif ($Fix -and $run.Output -ne '')
        {
            Write-Output "${file}: reformatted"
        }

        $script = @{
            Shfmt = $shfmt
            Path = $file
            ScriptText = [System.IO.File]::ReadAllText((Join-Path $root $file))
        }
        foreach ($finding in Find-ShellScriptFinding @script)
        {
            $count++
            Write-Output "${file}:$($finding.Line): [$($finding.Rule)] $($finding.Message)"
        }
        if ($count -gt 0)
        {
            $total += $count
            $failed++
        }
    }
}
catch
{
    # Whatever failed, the check could not run, which has an exit code of its own
    [System.Console]::Error.WriteLine("Shell form check could not run: $($_.Exception.Message)")
    exit 2
}

if ($total -gt 0)
{
    Write-Output "Shell form check failed: $total findings in $failed of $($files.Count) scripts."
    exit 1
}
Write-Output "Shell form check passed: $($files.Count) scripts."
exit 0
