#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Runs the Pester tests of the scripts, each test file in a process of its own and several at once.

.DESCRIPTION
It first installs the pinned modules Pester and PSScriptAnalyzer, and the downloaded tools of scripts/tool-pins.json and of the profiles, so that no test downloads them.
The pins of scripts/tool-pins-project.json are left out, because they can be very large.
Only a file that failed prints its output, and the last lines give the number of tests and files and the names of the failed tests, ten at most.
A file that ends without a result, takes longer than ten minutes or runs no test has failed.
Exit code 0 when every file passed, 1 when a file failed, when there is no test file or when the run could not start, and 3 when a module or a tool cannot be downloaded.
The local check runs it in a Linux container, and a person can run it on any system.
docs/500-operations/080-script-tests-on-linux.md describes it.

.PARAMETER Folders
The folders of the tests from the root of the repository, all of tests/scripts by default.
A list is one string with commas and no spaces, because pwsh -File passes it as one string.

.PARAMETER ThrottleLimit
The number of test files that run at once, at most 8 and at most a third of the processors by default.

.PARAMETER OldestPowerShell
Runs the tests with the pinned release of the oldest PowerShell that the scripts support, which is downloaded for Linux only.

.EXAMPLE
pwsh scripts/Invoke-ScriptTest.ps1

.EXAMPLE
pwsh scripts/Invoke-ScriptTest.ps1 -Folders tests/scripts/GitCommand,tests/scripts/PathGlob -ThrottleLimit 2
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string[]]$Folders = @('tests/scripts'),

    [ValidateRange('Positive')]
    [int]$ThrottleLimit,

    [switch]$OldestPowerShell
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckPester.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTools.psm1')
Import-Module (Join-Path $PSScriptRoot 'PinnedModule.psm1')

$root = Split-Path -Parent $PSScriptRoot
try
{
    Install-PinnedModule -Name Pester
    Install-PinnedModule -Name PSScriptAnalyzer
    foreach ($name in Get-ToolPinName)
    {
        if ($name -ne 'oldest-powershell' -and (Get-ToolPinLocation -Name $name).Shared -and
            (Get-ToolPin -Name $name).PSObject.Properties['archives'])
        {
            $null = Install-PinnedTool -Name $name
        }
    }

    $wanted = @(@(foreach ($value in $Folders) { $value -split ',' }) | Where-Object { $_ })
    # Combine takes a full path as it is
    $files = @(@(foreach ($folder in $wanted)
            {
                $searched = [System.IO.Path]::Combine($root, $folder)
                Get-ChildItem -LiteralPath $searched -Filter '*.Tests.ps1' -File -Recurse
            }) |
            Sort-Object -Property FullName -Culture 'en-US' -CaseSensitive -Unique)
    if ($files.Count -eq 0)
    {
        Write-Host "Failed: no test file in $($wanted -join ', ')."
        exit 1
    }

    $option = @{}
    if ($PSBoundParameters.ContainsKey('ThrottleLimit'))
    {
        $option.ThrottleLimit = $ThrottleLimit
    }
    if ($OldestPowerShell)
    {
        $option.PowerShellPath = Install-PinnedTool -Name 'oldest-powershell'
        # Some tests start pwsh by its name
        $env:PATH = "$(Split-Path -Parent $option.PowerShellPath)$([System.IO.Path]::PathSeparator)$env:PATH"
        Write-Host "The tests run with PowerShell $((Get-ToolPin -Name 'oldest-powershell').version)."
    }
    $results = @(Invoke-PesterFile -Root $root -Paths $files.FullName @option | ForEach-Object {
            if ($_.Problem)
            {
                Write-Host "==> $($_.Name) failed: $($_.Problem)"
                foreach ($line in $_.Line)
                {
                    Write-Host $line
                }
            }
            $_
        })

    $passed = 0
    $failed = 0
    $skipped = 0
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($result in $results)
    {
        if ($result.Count)
        {
            $passed += $result.Count.Passed
            $failed += $result.Count.Failed
            $skipped += $result.Count.Skipped
        }
        $names.AddRange($result.Failure)
    }
    $good = @($results | Where-Object { -not $_.Problem }).Count
    Write-Host "$passed tests passed, $failed failed and $skipped skipped. $good of $($files.Count) test files passed."
    foreach ($line in $names | Select-Object -First 10)
    {
        Write-Host $line
    }
    if ($good -ne $files.Count)
    {
        exit 1
    }
    exit 0
}
catch [System.Net.WebException]
{
    # One line, because the step of the local check reads it
    Write-Host "Download failed: $($_.Exception.Message -replace '\s*\r?\n\s*', ' ')"
    exit 3
}
catch
{
    Write-Host "Failed: $($_.Exception.Message)"
    exit 1
}
