# The step Coverage of the local check: the tests once more with the coverage of the assemblies that a settings file names, and the one Cobertura report of the run.
# scripts/LocalCheckProject.psm1 of the project calls it, and docs/500-operations/040-dotnet-local-check.md#the-coverage describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckDotnet.psm1')

function Get-ProjectFolder
{
    <#
    .SYNOPSIS
    The folders of the MSBuild projects of a repository, relative to its root, as a hashtable from the name of a project to a list.
    #>
    [OutputType([hashtable])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $folders = @{}
    $listing = @('ls-files', '--cached', '--others', '--exclude-standard', '*.*proj')
    foreach ($file in Invoke-Git -Path $Root -ArgumentList $listing -UnquotedPaths)
    {
        $name = [System.IO.Path]::GetFileNameWithoutExtension($file)
        $folders[$name] ??= [System.Collections.Generic.List[string]]::new()
        $folders[$name].Add($file.Contains('/') ?
            $file.Substring(0, $file.LastIndexOf('/', [System.StringComparison]::Ordinal) + 1) : '')
    }

    return $folders
}

function Resolve-MappedSourcePath
{
    <#
    .SYNOPSIS
    The path from the repository root of a source file whose path the build mapped, or $null when no file or several files fit.
    .DESCRIPTION
    A build with PathMap writes no real path into the symbols.
    The mapped path starts at the repository root, or with the name of the project in place of its folder.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [hashtable]$ProjectFolder
    )

    $mapped = $Path.Replace('\', '/') -replace '^(?:\./)+', ''
    $name, $rest = $mapped -split '/', 2
    $places = @($mapped) + @($ProjectFolder[$name] | Where-Object { $rest -and $null -ne $_ } | ForEach-Object { "$_$rest" })
    $found = @($places | Select-Object -Unique |
            Where-Object { Test-Path -LiteralPath (Join-Path $Root $_) -PathType Leaf })

    return $found.Count -eq 1 ? $found[0] : $null
}

function ConvertTo-RepositoryCoverageReport
{
    <#
    .SYNOPSIS
    Writes a Cobertura report with paths relative to the repository root and returns the share of the covered lines, from 0 to 1.
    .DESCRIPTION
    The coverage extension writes absolute paths, which no other machine can open, or the paths of PathMap, which no machine can.
    The report names the folder . as its source, so a tool that runs in the repository root finds the files.
    A report without a line or with a file outside the repository throws.
    #>
    [OutputType([double])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Destination
    )

    # The methods of .NET do not know the current location of PowerShell
    $Root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Root)
    $Path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $Destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
    $report = [System.Xml.XmlDocument]::new()
    $report.Load($Path)
    $coverage = $report.DocumentElement
    if ([int]$coverage.GetAttribute('lines-valid') -eq 0)
    {
        throw 'the coverage report holds no line, because the settings match no assembly that the tests load or the build writes no symbols for it'
    }

    $projects = $null
    foreach ($class in $coverage.SelectNodes('packages/package/classes/class'))
    {
        $file = $class.GetAttribute('filename')
        if (-not [System.IO.Path]::IsPathRooted($file))
        {
            $projects ??= Get-ProjectFolder -Root $Root
            $relative = Resolve-MappedSourcePath -Root $Root -Path $file -ProjectFolder $projects
            if (-not $relative)
            {
                throw "the coverage report names a mapped path that fits no file or several files of the repository: $file"
            }
            $class.SetAttribute('filename', $relative)
            continue
        }
        $relative = [System.IO.Path]::GetRelativePath($Root, $file).Replace('\', '/')
        if ([System.IO.Path]::IsPathRooted($relative) -or $relative -cmatch '^\.\./')
        {
            throw "the coverage report names a file outside the repository: $file"
        }
        $class.SetAttribute('filename', $relative)
    }

    $source = $report.CreateElement('source')
    $source.InnerText = '.'
    $sources = $report.CreateElement('sources')
    $null = $sources.AppendChild($source)
    $null = $coverage.PrependChild($sources)

    $null = New-Item -ItemType Directory -Path (Split-Path -Parent $Destination) -Force
    $report.Save($Destination)

    return [double]::Parse($coverage.GetAttribute('line-rate'), [cultureinfo]::InvariantCulture)
}

function Get-CoverageReportFile
{
    <#
    .SYNOPSIS
    The Cobertura reports that hold the whole result of a run: the merged one, or the only one.
    .DESCRIPTION
    dotnet test merges the reports of several test projects and target frameworks into the folder merged, and it leaves the report of a single one as it is.
    #>
    [OutputType([System.IO.FileInfo[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $merged = Join-Path $Path 'merged'
    $folder = (Test-Path -LiteralPath $merged -PathType Container) ? $merged : $Path

    return [System.IO.FileInfo[]]@(
        Get-ChildItem -LiteralPath $folder -Filter '*.cobertura.xml' -File -ErrorAction Ignore)
}

function Invoke-CoverageStep
{
    <#
    .SYNOPSIS
    Runs the tests of one configuration with coverage, after the step that builds it, and writes one report with paths relative to the repository.
    .DESCRIPTION
    Every test project of Project needs the package Microsoft.Testing.Extensions.CodeCoverage, and those that Get-DotnetTestArgument names for HangTimeout.
    SettingsFile names the assemblies that count, and Report the file of the report, both relative to the root of the repository.
    An old report is removed first, so a failed run leaves none behind.
    A low share of covered lines does not fail the step.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log,

        [Parameter(Mandatory)]
        [string]$Project,

        [Parameter(Mandatory)]
        [string]$Configuration,

        [Parameter(Mandatory)]
        [string]$HangTimeout,

        [string]$SettingsFile = 'tests/code-coverage.xml',

        [string]$Report = 'artifacts/coverage/coverage.cobertura.xml',

        [string]$Platform,

        [AllowEmptyCollection()]
        [string[]]$Arguments = @(),

        [ValidateSet('Windows', 'Linux', 'MacOS')]
        [string[]]$OperatingSystem = @(),

        [System.Collections.IDictionary]$Environment = @{}
    )

    $destination = Join-Path $Context.Root $Report
    Remove-Item -LiteralPath $destination -Force -ErrorAction Ignore
    $settingsPath = Join-Path $Context.Root $SettingsFile
    if (-not (Test-Path -LiteralPath $settingsPath -PathType Leaf))
    {
        return New-StepResult -Status FAIL -Detail "$SettingsFile does not exist"
    }

    # The log has its own name for each step, so two coverage steps of one run do not mix their reports
    $results = Join-Path $Context.LogDirectory ([System.IO.Path]::GetFileNameWithoutExtension($Log))
    $test = @{ Project = $Project; Configuration = $Configuration; Platform = $Platform; HangTimeout = $HangTimeout }
    $dotnetArguments = @(Get-DotnetTestArgument @test) +
    @('--results-directory', $results, '--coverage', '--coverage-output-format', 'cobertura',
        '--coverage-settings', $settingsPath) + $Arguments
    $request = @{
        Context = $Context
        Log = $Log
        Project = $Project
        Arguments = $dotnetArguments
        OperatingSystem = $OperatingSystem
        Environment = $Environment
    }
    $result = Invoke-DotnetStep @request
    if ($result.Status -ne 'PASS')
    {
        return $result
    }

    $files = @(Get-CoverageReportFile -Path $results)
    if ($files.Count -ne 1)
    {
        return New-StepResult -Status FAIL -Detail "expected one coverage report in $results, found $($files.Count)"
    }
    $rate = ConvertTo-RepositoryCoverageReport -Root $Context.Root -Path $files[0].FullName -Destination $destination
    $percent = [math]::Round($rate * 100, 1).ToString([cultureinfo]::InvariantCulture)

    return New-StepResult -Status PASS -Detail "$percent % of the lines covered, $Report"
}

Export-ModuleMember -Function ConvertTo-RepositoryCoverageReport, Invoke-CoverageStep
