# The CodeQL step of the local check (the part codeql): the same analysis as .github/workflows/codeql-analysis.yml, run on this machine.
# docs/500-operations/060-codeql.md describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckStorage.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTools.psm1')
Import-Module (Join-Path $PSScriptRoot 'SarifFilter.psm1')

# The workflow reads the same file in its step "Filter the SARIF results".
$script:SarifFilterPath = '.github/codeql/sarif-filter.txt'
$script:CodeQLConfigPath = '.github/codeql/codeql-config.yml'

function Read-CodeQLPack
{
    <#
    .SYNOPSIS
    The packs of the CodeQL configuration file as name@version, and a failure for a pack without a version.
    .DESCRIPTION
    The file pins the packs, so the workflow and this step run the same versions.
    A line is a pack when it is a list entry under a packs: key, with or without a language key between them.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $inPacks = $false
    foreach ($text in Get-Content -LiteralPath $Path)
    {
        # A comment of YAML starts at the line or after white space
        $line = $text -replace '(^|\s)#.*$', ''
        if ($line -match '^\S')
        {
            $inPacks = $line -match '^packs:\s*\z'
        }
        elseif ($inPacks -and $line -match '^\s*-\s*(?<Quote>["'']?)(?<Pack>[^\s"'']+)\k<Quote>\s*\z')
        {
            $pack = $Matches.Pack
            if ($pack -notmatch '^[^@:]+@[^@:]+(:.*)?\z')
            {
                throw [System.IO.InvalidDataException]::new("The pack $pack in $Path has no version: write it as name@version.")
            }
            $pack
        }
    }
}

function Invoke-CodeQLStep
{
    <#
    .SYNOPSIS
    Builds a CodeQL database of the C# code, analyses it and the workflows, and fails on any result that the SARIF filter keeps and on any entry of the filter whose count does not hold.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Context', Justification = 'Every step takes the context of the run, though this one does not need it (2026-12-23).')]
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log,

        # The command that compiles every project again, because the analysis sees only what the compiler reads meanwhile
        [Parameter(Mandatory)]
        [string]$BuildCommand
    )

    try
    {
        $filter = @(Read-SarifFilter -Path $script:SarifFilterPath)
        $packs = @(Read-CodeQLPack -Path $script:CodeQLConfigPath)
    }
    catch [System.IO.InvalidDataException], [System.Management.Automation.ItemNotFoundException],
    [System.IO.IOException], [System.UnauthorizedAccessException]
    {
        # A file that cannot be used is a finding of the step, and any other error fails the step in the run
        return New-StepResult -Status FAIL -Detail $_.Exception.Message
    }
    try
    {
        $codeql = Install-PinnedTool -Name codeql
    }
    catch [System.NotSupportedException], [System.Net.WebException]
    {
        return New-StepResult -Status SKIP -Detail $_.Exception.Message
    }
    catch [System.IO.InvalidDataException], [System.IO.IOException], [System.UnauthorizedAccessException]
    {
        # A wrong checksum, a wrong pin or a folder that cannot be written is a finding of the step, and any other error fails the step in the run
        return New-StepResult -Status FAIL -Detail $_.Exception.Message
    }
    $codeql | Add-Content -LiteralPath $Log

    # Without the option the CLI keeps the packs and its compiled queries in ~/.codeql
    $storageRoot = Initialize-LocalCheckStorageRoot
    [string[]]$caches = if ($storageRoot) { "--common-caches=$(Join-Path $storageRoot 'tools/codeql-caches')" }
    else { @() }

    # The databases are large and live outside the repository, so the clean-tree step does not see them.
    $work = Join-Path (Initialize-LocalCheckWorkDirectory) ('codeql-{0:yyyyMMdd-HHmmss}-{1}' -f
        [System.TimeProvider]::System.GetLocalNow(), $PID)
    $null = New-Item -ItemType Directory -Force -Path $work
    $sarifDirectory = Join-Path (Split-Path -Parent $Log) 'codeql-sarif'
    $null = New-Item -ItemType Directory -Force -Path $sarifDirectory
    try
    {
        foreach ($pack in $packs)
        {
            $code = Invoke-Logged $Log $codeql (@('pack', 'download', $pack) + $caches)
            if ($code -ne 0)
            {
                return New-StepResult -Status SKIP -Detail "download of the CodeQL pack $pack failed (exit code $code)"
            }
        }

        # The workflow hands this file to the CodeQL CLI together with the security-and-quality suite.
        $config = Join-Path $work 'codeql-config.yml'
        $lines = @(Get-Content -LiteralPath $script:CodeQLConfigPath) + @('', 'queries:', '  - uses: security-and-quality')
        $lines | Set-Content -LiteralPath $config -Encoding utf8NoBOM

        $csharpDatabase = Join-Path $work 'csharp'
        $createDatabase = @('database', 'create', $csharpDatabase, '--language=csharp', '--build-mode=manual',
            "--codescanning-config=$config", '--command', $BuildCommand) + $caches
        # The C# extractor copies generated source files into the temporary folder and leaves them there, so the build gets a folder that goes with the work folder
        $temporary = Join-Path $work 'temp'
        $null = New-Item -ItemType Directory -Force -Path $temporary
        # Windows reads TMP and TEMP, the other systems read TMPDIR
        # MSBuild may not reuse its processes meanwhile, because one that stays would keep the folder for later builds
        $code = Invoke-Logged $Log $codeql $createDatabase -Environment @{
            TMP = $temporary
            TEMP = $temporary
            TMPDIR = $temporary
            MSBUILDDISABLENODEREUSE = '1'
        }
        if ($code -ne 0)
        {
            return New-StepResult -Status FAIL -Detail "database create for csharp failed (exit code $code)"
        }
        $csharpSarif = Join-Path $sarifDirectory 'csharp.sarif'
        $code = Invoke-Logged $Log $codeql (@('database', 'analyze', $csharpDatabase, '--format=sarif-latest',
                "--output=$csharpSarif", '--sarif-category=/language:csharp', '--threat-model=local') + $caches)
        if ($code -ne 0)
        {
            return New-StepResult -Status FAIL -Detail "the analysis for csharp failed (exit code $code)"
        }

        $actionsDatabase = Join-Path $work 'actions'
        $actionsSarif = Join-Path $sarifDirectory 'actions.sarif'
        $createActions = @('database', 'create', $actionsDatabase, '--language=actions', '--build-mode=none') + $caches
        # The extractor runs its autobuild-impl.ps1 with powershell.exe -File on Windows, and Windows PowerShell 5.1 forbids every script by its default policy Restricted
        # The variable sets the policy of the process scope, so the machine and the user keep theirs, and a policy of Group Policy still wins
        $code = Invoke-Logged $Log $codeql $createActions -Environment @{ PSExecutionPolicyPreference = 'Bypass' }
        if ($code -ne 0)
        {
            return New-StepResult -Status FAIL -Detail "database create for actions failed (exit code $code)"
        }
        $code = Invoke-Logged $Log $codeql (@('database', 'analyze', $actionsDatabase, '--format=sarif-latest',
                "--output=$actionsSarif", '--sarif-category=/language:actions') + $caches)
        if ($code -ne 0)
        {
            return New-StepResult -Status FAIL -Detail "the analysis for actions failed (exit code $code)"
        }
    }
    finally
    {
        if (Test-Path -LiteralPath $work)
        {
            # A folder that cannot be deleted must not hide the result or the error of the analysis
            Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction Continue
        }
    }

    # The workflow filters the C# results alone, so the results of the workflows pass through an empty filter.
    $csharp = Update-SarifResult -Path $csharpSarif -Filter $filter
    $results = @($csharp.Kept) + @((Update-SarifResult -Path $actionsSarif -Filter @()).Kept)
    "Removed by $($script:SarifFilterPath):" | Add-Content -LiteralPath $Log
    $csharp.Removed | Where-Object { $null -ne $_.Entry.Count } |
        ForEach-Object { "  $($_.Location) $($_.Rule) (line $($_.Entry.Line))" } | Add-Content -LiteralPath $Log
    $uncounted = @($csharp.Removed | Where-Object { $null -eq $_.Entry.Count }).Count
    "  and $uncounted result(s) by the entries without a count" | Add-Content -LiteralPath $Log
    $problems = @(Get-SarifFilterCountProblem -Filter $filter -Removed @($csharp.Removed))
    "SARIF: $sarifDirectory" | Add-Content -LiteralPath $Log
    if ($problems)
    {
        'Entries of the filter whose count does not hold:' | Add-Content -LiteralPath $Log
        @(foreach ($problem in $problems) { "  $problem" }) | Add-Content -LiteralPath $Log
    }
    if (-not $results -and -not $problems)
    {
        return New-StepResult -Status PASS -Detail "no results. SARIF in $sarifDirectory"
    }
    if (-not $results)
    {
        return New-StepResult -Status FAIL -Detail "$($problems.Count) entry(ies) of $($script:SarifFilterPath) removed a different number of results than their count (see the log). SARIF in $sarifDirectory"
    }
    "$($results.Count) result(s) by rule:" | Add-Content -LiteralPath $Log
    $results | Group-Object -Property Rule, Level | Sort-Object -Property Count -Descending |
        ForEach-Object { "  $($_.Count)  $($_.Group[0].Rule) ($($_.Group[0].Level))" } | Add-Content -LiteralPath $Log
    'First 20 results:' | Add-Content -LiteralPath $Log
    $results | Select-Object -First 20 | ForEach-Object { "  $($_.Location) $($_.Rule) $($_.Message)" } |
        Add-Content -LiteralPath $Log
    "SARIF: $sarifDirectory" | Add-Content -LiteralPath $Log
    $countNote = if ($problems) { ", and $($problems.Count) entry(ies) of the filter with a wrong count" } else { '' }
    New-StepResult -Status FAIL -Detail "$($results.Count) CodeQL result(s)$countNote. SARIF in $sarifDirectory"
}

Export-ModuleMember -Function Read-CodeQLPack, Invoke-CodeQLStep
