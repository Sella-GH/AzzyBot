#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Lints and formats the PowerShell of a repository with PSScriptAnalyzer and its one settings file.

.DESCRIPTION
Runs Invoke-ScriptAnalyzer with PSScriptAnalyzerSettings.psd1 over the *.ps1, *.psm1 and *.psd1 files that differ from the base and prints each finding as path:line: [rule] message.
Those are the files that differ, in the working tree, from the merge base of HEAD with the base, staged or not, and the untracked ones that are not ignored.
Every file is analysed with -All, when that cannot be told, when nothing differs, and when the settings, the version of PSScriptAnalyzer, the check or what it loads differs.
The first line of the output says which of the two it is, and the last one how many files were analysed.
Beside the default rules of the analyser it runs our own of PowerShellRules.psm1, which stands beside this script, also for the repository of -Path.
It compares the types of the parameters over all files, analysed or not, with PowerShellParameterName.psm1, because one name has one type.
Then checks the format: Invoke-Formatter with the same settings must not change any file.
The files that it would change are listed, and the script fails.
With -Fix the formatter rewrites those files instead, and each file keeps its own line endings.
The script then analyses the rewritten files again, so that it reports only what is still there.
Exit code 0 means no finding and nothing to reformat, also for a repository without a PowerShell file, 1 means findings or files to reformat, and 2 that the check could not run.
The version of PSScriptAnalyzer is its pin in scripts/tool-pins.json, and it is installed for the current user from the PowerShell Gallery when it is missing.
docs/500-operations/020-powershell-check.md describes the check.

PSScriptAnalyzer 1.25 runs its rules on parallel tasks that share state, and a run then fails or hangs now and then (a null reference, a missing Get-Command).
The script therefore does its work in child processes with DOTNET_PROCESSOR_COUNT=1, which makes the rules run mostly one after the other, and a time limit.
Up to eight of them run at once, each with a part of the files to analyse, because the analyser loads our own rules again for each file.
A part is tried up to five times while it crashes or hangs, and a finding is a result, never a reason to repeat.
With -Fix the script writes the files only after every part has succeeded, so a check that could not run has changed no file, unless only the second analysis failed.
The variable, the time limit, the repeats and the pass of its own for PSUseCorrectCasing go with the first release that holds https://github.com/PowerShell/PSScriptAnalyzer/pull/2206.

.PARAMETER Fix
Rewrite the files that the formatter would change, instead of failing on them.

.PARAMETER Path
The root of the repository to check, whose PSScriptAnalyzerSettings.psd1 is used. The root of the repository that holds the script when omitted. Every file of another repository is analysed.

.PARAMETER Base
A commit or a ref. The files to analyse are those that differ from the merge base of Base and HEAD. When omitted, origin/main, or the local main in a repository without a remote.

.PARAMETER All
Analyses every file: for an audit, or in a clone that shows no change.

.EXAMPLE
./scripts/Test-PowerShell.ps1

.EXAMPLE
./scripts/Test-PowerShell.ps1 -Fix

.EXAMPLE
./scripts/Test-PowerShell.ps1 -All
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$Fix,

    [string]$Path = (Join-Path $PSScriptRoot '..'),

    [string]$Base = '',

    [switch]$All
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'PinnedModule.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellCheckScope.psm1')
Import-Module (Join-Path $PSScriptRoot 'PowerShellParameterName.psm1')

try
{
    # PSScriptAnalyzer then loads none of our own rules and says nothing, so the check would pass without them
    if ($PSScriptRoot -match '[\[\]]')
    {
        throw "The check cannot run from $PSScriptRoot, because PSScriptAnalyzer takes the brackets in the path for a pattern. Move the checkout to a folder without them."
    }
    # It only warns about rules that it cannot load, and the check would pass without them, so the load happens here once, where it stops the run
    Import-Module (Join-Path $PSScriptRoot 'PowerShellRules.psm1')

    $root = (Resolve-Path -LiteralPath $Path).ProviderPath
    $settings = Join-Path $root 'PSScriptAnalyzerSettings.psd1'
    # A child gets the files to analyse from its parent
    $files = @(
        if ($env:TEST_POWERSHELL_PART)
        {
            [string[]](ConvertFrom-Json -InputObject ([System.Console]::In.ReadToEnd()))
        }
        else
        {
            Invoke-Git -Path $root -ArgumentList @(
                'ls-files', '--cached', '--others', '--exclude-standard', '*.ps1', '*.psm1', '*.psd1') -UnquotedPaths |
                Where-Object { Test-Path -LiteralPath (Join-Path $root $_) } |
                Sort-Object -Culture 'en-US' -Unique -CaseSensitive
        }
    )
}
catch
{
    # Whatever failed, the check could not run, which has an exit code of its own
    [System.Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}
if ($files.Count -eq 0)
{
    Write-Host 'PowerShell check passed: no PowerShell files.'
    exit 0
}

function Start-PartJob
{
    <#
    .SYNOPSIS
    Starts the child processes that analyse the files, each with a part of them, as one job, and returns nothing without a file.
    #>
    [OutputType([System.Management.Automation.Job])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$File
    )

    if ($File.Count -eq 0)
    {
        return
    }

    # Half of the processors stay free for the other work of the machine
    [int]$half = [math]::Floor([System.Environment]::ProcessorCount / 2)
    $count = [math]::Min([math]::Clamp($half, 1, 8), $File.Count)
    # Only ASCII, because the encoding of the console decides what a child reads
    $list = ConvertTo-Json -InputObject $File -Depth 1 -Compress -EscapeHandling EscapeNonAscii
    1..$count | ForEach-Object -ThrottleLimit $count -AsJob -Parallel {
        Set-StrictMode -Version Latest
        $ErrorActionPreference = 'Stop'
        $reason = ''
        for ($attempt = 1; $attempt -le 5; $attempt++)
        {
            $info = [System.Diagnostics.ProcessStartInfo]::new([System.Environment]::ProcessPath)
            foreach ($argument in '-NoProfile', '-NonInteractive', '-File', $using:PSCommandPath, '-Path',
                $using:Root)
            {
                $info.ArgumentList.Add($argument)
            }
            $info.Environment['DOTNET_PROCESSOR_COUNT'] = '1'
            $info.Environment['TEST_POWERSHELL_PART'] = "$_/$using:count"
            $info.RedirectStandardInput = $true
            $info.RedirectStandardOutput = $true
            $info.RedirectStandardError = $true
            $process = [System.Diagnostics.Process]::Start($info)
            $stdout = $process.StandardOutput.ReadToEndAsync()
            $stderr = $process.StandardError.ReadToEndAsync()
            try
            {
                $process.StandardInput.Write($using:list)
                $process.StandardInput.Close()
            }
            catch [System.IO.IOException]
            {
                # A child that ended before it read the list, which its exit code reports below
                $reason = $_.Exception.Message
            }
            if (-not $process.WaitForExit(300000))
            {
                $process.Kill($true)
                $reason = 'The run did not finish in five minutes.'
                continue
            }
            if ($process.ExitCode -eq 0)
            {
                # A warning of the analyser can stand in front of the result, which is the last line
                $lines = @($stdout.GetAwaiter().GetResult().TrimEnd() -split '\r?\n')
                return [pscustomobject]@{
                    Passed = $true
                    Error = ''
                    Warning = @($lines | Select-Object -SkipLast 1)
                    File = @($lines[-1] | ConvertFrom-Json)
                }
            }
            $reason = $stderr.GetAwaiter().GetResult().Trim()
        }

        return [pscustomobject]@{ Passed = $false; Error = $reason; Warning = @(); File = @() }
    }
}

function Receive-PartJob
{
    <#
    .SYNOPSIS
    Waits for the job of Start-PartJob and returns Warning, what the analyser warned about, and File, the results in the order of the names.
    .DESCRIPTION
    Throws when a part failed in each of its runs, and when the parts returned another number of files than FileCount.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [AllowNull()]
        [System.Management.Automation.Job]$Job,

        [Parameter(Mandatory)]
        [int]$FileCount
    )

    # The job goes with this process, because -AutoRemoveJob sometimes fails on a job that has already ended
    $parts = @(if ($null -ne $Job) { $Job | Receive-Job -Wait })
    $broken = @($parts | Where-Object { -not $_.Passed })
    if ($broken.Count -gt 0)
    {
        throw "PSScriptAnalyzer failed in five runs: $($broken[0].Error)"
    }
    $results = @(@(foreach ($part in $parts) { $part.File }) | Sort-Object Name)
    if ($results.Count -ne $FileCount)
    {
        throw "The parts of the check returned $($results.Count) of $FileCount files. Run the check again when no other program changes the files."
    }

    return [pscustomobject]@{ Warning = @(foreach ($part in $parts) { $part.Warning }); File = $results }
}

# A variable of its own marks a child and holds its part, because a machine can set the number of processors for every process
if (-not $env:TEST_POWERSHELL_PART)
{
    try
    {
        $scope = Get-PowerShellCheckScope -Root $root -File $files -Base $Base -All:$All
        Write-Host $scope.Summary
        $selected = @($scope.File)
        $version = Get-PinnedModuleVersion -Name PSScriptAnalyzer

        $job = $null
        if ($selected.Count -gt 0)
        {
            Install-PinnedModule -Name PSScriptAnalyzer
            $job = Start-PartJob -Root $root -File $selected
        }
        # A rule of the analyser sees one file, so the names are compared here, over every file, and they are read while the parts run
        $declarations = @(
            foreach ($file in $files)
            {
                $errors = $null
                $ast = [System.Management.Automation.Language.Parser]::ParseFile(
                    (Join-Path $root $file), [ref]$null, [ref]$errors)
                # A file that does not parse shows only some of its parameters
                if ($errors.Count -eq 0)
                {
                    Get-PowerShellParameterDeclaration -ScriptBlockAst $ast -Path $file
                }
            }
        )
        $conflicts = @(Find-UseOneParameterTypeFinding -Declaration $declarations)

        $checked = Receive-PartJob -Job $job -FileCount $selected.Count
        $results = @($checked.File)
        $warnings = @($checked.Warning)
        $rewritten = @(if ($Fix) { foreach ($result in $results) { if ($null -ne $result.Formatted) { $result } } })
        if ($rewritten.Count -gt 0)
        {
            foreach ($result in $rewritten)
            {
                [System.IO.File]::WriteAllBytes((Join-Path $root $result.Name),
                    [System.Convert]::FromBase64String($result.Formatted))
                Write-Host "$($result.Name): reformatted"
            }
            # The findings so far are of the text before the rewrite, which can have removed them, moved them to another line or made a line too long
            $names = [string[]]@(foreach ($result in $rewritten) { $result.Name })
            $again = Receive-PartJob -Job (Start-PartJob -Root $root -File $names) -FileCount $names.Count
            $results = @(@($results | Where-Object { $_.Name -cnotin $names }) + @($again.File) | Sort-Object Name)
            $warnings += @($again.Warning)
        }
    }
    catch
    {
        # Whatever failed, the check could not run, which has an exit code of its own
        [System.Console]::Error.WriteLine($_.Exception.Message)
        exit 2
    }

    Write-Host "PSScriptAnalyzer $version"
    foreach ($warning in $warnings)
    {
        Write-Host $warning
    }
    $failed = $false
    foreach ($result in $results)
    {
        foreach ($finding in $result.Finding)
        {
            $failed = $true
            Write-Host "$($result.Name):$finding"
        }
        if ($null -ne $result.Formatted)
        {
            $failed = $true
            Write-Host "$($result.Name): would be reformatted by Invoke-Formatter"
        }
    }

    foreach ($conflict in $conflicts)
    {
        $failed = $true
        Write-Host "$($conflict.File):$($conflict.Line): [UseOneParameterType] $($conflict.Message)"
    }

    $share = "$($selected.Count) of $($files.Count) files analysed"
    if ($failed)
    {
        Write-Host "PowerShell check failed. Run scripts/Test-PowerShell.ps1 -Fix for the format. Fix or suppress the findings (docs/500-operations/020-powershell-check.md). $share."
        exit 1
    }
    Write-Host "PowerShell check passed: $share."
    exit 0
}

# The analyser can leave tasks behind that keep the process alive, so every end of the child is an explicit exit
function Stop-Check
{
    [CmdletBinding()]
    param([int]$ExitCode)

    [System.Console]::Out.Flush()
    [System.Environment]::Exit($ExitCode)
}

try
{
    Import-Module PSScriptAnalyzer -RequiredVersion (Get-PinnedModuleVersion -Name PSScriptAnalyzer)

    # PSUseCorrectCasing runs in a pass of its own, with the same settings file, because it crashes when another rule uses the shared cache of commands at the same time (https://github.com/PowerShell/PSScriptAnalyzer/issues/1708)
    $data = Import-PowerShellDataFile -LiteralPath $settings
    $mainSettings = @{} + $data
    $excluded = @(if ($data.ContainsKey('ExcludeRules')) { $data.ExcludeRules })
    $mainSettings.ExcludeRules = $excluded + 'PSUseCorrectCasing'
    $casingSettings = @{
        IncludeRules = @('PSUseCorrectCasing')
        Rules = @{ PSUseCorrectCasing = $data.Rules.PSUseCorrectCasing }
    }
    if ($data.ContainsKey('Severity'))
    {
        # The first pass already reports what does not parse
        $casingSettings.Severity = [string[]]@($data.Severity | Where-Object { $_ -ne 'ParseError' })
    }

    # An absolute path, because the analyser reads a relative one from the current folder
    $ownRules = Join-Path $PSScriptRoot 'PowerShellRules.psm1'

    # The largest files first and dealt out in turn, so that the parts take about the same time
    [int]$part, [int]$count = $env:TEST_POWERSHELL_PART -split '/', 2
    $sorted = @($files | Sort-Object { (Get-Item -LiteralPath (Join-Path $root $_) -Force).Length }, { $_ } -Descending)
    $results = @(
        for ($index = $part - 1; $index -lt $sorted.Count; $index += $count)
        {
            $file = $sorted[$index]
            $path = Join-Path $root $file
            # The analyser has no -LiteralPath, and passes over a file such as [a].ps1 without a word when its name is taken for a pattern
            $pattern = [System.Management.Automation.WildcardPattern]::Escape($path)
            $withOwnRules = @{
                Path = $pattern
                Settings = $mainSettings
                CustomRulePath = $ownRules
                IncludeDefaultRules = $true
            }
            $findings = @(
                Invoke-ScriptAnalyzer @withOwnRules -ErrorAction Stop
                Invoke-ScriptAnalyzer -Path $pattern -Settings $casingSettings -ErrorAction Stop
            )
            $texts = @($findings | Sort-Object Line, RuleName | ForEach-Object { "$([math]::Max($_.Line, 1)): [$($_.RuleName)] $($_.Message)" })

            $bytes = [System.IO.File]::ReadAllBytes($path)
            $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
            $skip = if ($hasBom) { 3 } else { 0 }
            $text = [System.Text.UTF8Encoding]::new($false).GetString($bytes, $skip, $bytes.Length - $skip)
            # The formatter works on LF, and the file keeps its own line endings (the checkout can differ from Git)
            $crlf = $text.Contains("`r`n")
            $lf = $text.Replace("`r`n", "`n")
            $formatted = Invoke-Formatter -ScriptDefinition $lf -Settings $settings -ErrorAction Stop
            $content = $null
            if ($formatted -cne $lf)
            {
                if ($crlf)
                {
                    $formatted = $formatted.Replace("`r`n", "`n").Replace("`n", "`r`n")
                }
                $encoding = [System.Text.UTF8Encoding]::new($hasBom)
                $content = [System.Convert]::ToBase64String(
                    [byte[]]($encoding.GetPreamble() + $encoding.GetBytes($formatted)))
            }

            [pscustomobject]@{ Name = $file; Finding = $texts; Formatted = $content }
        }
    )
    # Only ASCII, because the encoding of the console decides what a child writes
    Write-Output (ConvertTo-Json -InputObject $results -Depth 3 -Compress -EscapeHandling EscapeNonAscii)
    Stop-Check 0
}
catch
{
    [System.Console]::Error.WriteLine($_.Exception.Message)
    Stop-Check 2
}
