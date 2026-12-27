# The steps of the local check for a documentation site that DocFX builds: the tools, the reference of a library, and the site with its menu.
# scripts/LocalCheckProject.psm1 of the project calls them, and docs/500-operations/180-documentation-site.md describes them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')

$script:Site = 'docs/site'
$script:Guides = 'docs/300-guides'
$script:MenuTarget = '^\s*(?:-\s+)?(?:href|topicHref):\s*(?<Quote>["'']?)(?<Target>[^"''#?]+?)(?:[#?][^"''\s]*)?\k<Quote>\s*(?:#.*)?\z'

function Get-DocfxMenuGap
{
    <#
    .SYNOPSIS
    The guides that the menu of the site does not name, as paths from the root of the repository.
    .DESCRIPTION
    DocFX builds such a page without a warning, and no reader finds it.
    The letter case counts, because the site is served from Linux.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $folder = Join-Path $Root $script:Guides
    if (-not (Test-Path -LiteralPath $folder -PathType Container))
    {
        return
    }

    $siteFolder = Join-Path $Root $script:Site
    $targets = foreach ($line in Get-Content -LiteralPath (Join-Path $siteFolder 'toc.yml'))
    {
        if ($line -cmatch $script:MenuTarget)
        {
            [System.IO.Path]::GetFullPath((Join-Path $siteFolder $Matches.Target))
        }
    }
    $named = [System.Collections.Generic.HashSet[string]]::new([string[]]@($targets), [System.StringComparer]::Ordinal)

    foreach ($file in Get-ChildItem -LiteralPath $folder -Filter '*.md' -File | Sort-Object -Property Name)
    {
        if (-not $named.Contains([System.IO.Path]::GetFullPath((Join-Path $folder $file.Name))))
        {
            "$($script:Guides)/$($file.Name)"
        }
    }
}

function Invoke-DocfxRestoreStep
{
    <#
    .SYNOPSIS
    Restores the tools of .config/dotnet-tools.json, which pins DocFX.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Context', Justification = 'Every step takes the context of the run, though this one does not need it (2026-12-27).')]
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    return Invoke-CommandStep -Log $Log -FilePath 'dotnet' -Arguments 'tool', 'restore'
}

function Invoke-DocfxMetadataStep
{
    <#
    .SYNOPSIS
    Builds the library and writes the pages of its reference, without the page of a type that no longer exists.
    .DESCRIPTION
    DocFX loads the analysers that the build writes, and warns without them.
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
        [string]$Project
    )

    # A project that is up to date hides its warnings
    $build = 'build', $Project, '-c', 'Release', '--no-incremental', '-warnaserror'
    $code = Invoke-Logged -Log $Log -FilePath 'dotnet' -Arguments $build
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail "the build of $Project failed with exit code $code"
    }

    # DocFX leaves the old pages, and the index.md beside them is written by hand
    $reference = [System.Management.Automation.WildcardPattern]::Escape((Join-Path $Context.Root "$($script:Site)/api"))
    Remove-Item -Force -Path "$reference/*.yml", "$reference/.manifest" -ErrorAction Ignore

    $metadata = 'docfx', 'metadata', "$($script:Site)/docfx.json", '--warningsAsErrors'
    return Invoke-CommandStep -Log $Log -FilePath 'dotnet' -Arguments $metadata
}

function Invoke-DocfxBuildStep
{
    <#
    .SYNOPSIS
    Builds the site, and fails on a warning of DocFX and on a guide that the menu does not name.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $build = 'docfx', 'build', "$($script:Site)/docfx.json", '--warningsAsErrors'
    $result = Invoke-CommandStep -Log $Log -FilePath 'dotnet' -Arguments $build
    $missing = @(Get-DocfxMenuGap -Root $Context.Root)
    if ($missing.Count -eq 0)
    {
        return $result
    }

    $gap = "not in the menu $($script:Site)/toc.yml: $($missing -join ', ')"
    $gap | Add-Content -LiteralPath $Log
    return New-StepResult -Status FAIL -Detail (@($result.Detail, $gap).Where({ $_ }) -join ', ')
}

Export-ModuleMember -Function Get-DocfxMenuGap, Invoke-DocfxRestoreStep, Invoke-DocfxMetadataStep,
Invoke-DocfxBuildStep
