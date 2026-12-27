# The NuGet packages and packs that a publish holds, read from the restore output of a project, each with its folder.
# docs/500-operations/070-third-party-notices.md describes the notices that are written from them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DotnetCommand.psm1')

function Get-ThirdPartyAssetsPath
{
    <#
    .SYNOPSIS
    The path of project.assets.json of a project, as MSBuild evaluates it.
    .DESCRIPTION
    A project with several target frameworks sets ProjectAssetsFile only for each framework, so its MSBuildProjectExtensionsPath, where the restore writes the file, stands in.
    MSBuild runs from the folder of the project, so that a global.json there counts.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Project
    )

    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Project)
    if (-not (Test-Path -LiteralPath $full -PathType Leaf))
    {
        throw "There is no project file at $full."
    }
    $folder = Split-Path -Parent $full

    Push-Location -LiteralPath $folder
    try
    {
        $path = Get-MSBuildProperty -Project $full -Name 'ProjectAssetsFile'
        if (-not $path)
        {
            $extensions = Get-MSBuildProperty -Project $full -Name 'MSBuildProjectExtensionsPath'
            if ($extensions)
            {
                $path = Join-Path $extensions 'project.assets.json'
            }
        }
    }
    finally
    {
        Pop-Location
    }
    if (-not $path)
    {
        throw "MSBuild gives no path of project.assets.json for $full."
    }

    return [System.IO.Path]::GetFullPath($path, $folder)
}

function Get-DotnetRoot
{
    [OutputType([string[]])]
    [CmdletBinding()]
    param()

    # DOTNET_ROOT and the folder of the dotnet command, where the packs of the SDK and its workloads lie.
    # An SDK whose folder the user cannot write, such as one from a package manager, keeps the packs of its workloads in ~/.dotnet
    $command = Get-Command dotnet -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $roots = @(
        $env:DOTNET_ROOT
        if ($command)
        {
            $item = Get-Item -LiteralPath $command.Source
            Split-Path -Parent ($item.ResolvedTarget ?? $item.FullName)
        }
        Join-Path $HOME '.dotnet'
    )

    return [string[]]@($roots | Where-Object { $_ } | Select-Object -Unique)
}

function Get-ThirdPartyPackage
{
    <#
    .SYNOPSIS
    The packages of the target of a runtime identifier, the packs that the restore downloaded and the optional packs that are installed.
    .DESCRIPTION
    A package is looked up in the package folders of the restore, then in PackageFolder, and then below packs of each DotnetRoot.
    OptionalPack holds the names of packs below packs of a dotnet root, with the wildcards * and ?, such as the packs of a workload, which the restore output does not name.
    A list with commas counts as several names, because pwsh -File passes a list as one string.
    A name that no installed pack matches gives a warning.
    Throws when there is no restore output or no target for the runtime identifier.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Id, Version, Folder, which is $null when no candidate exists, Candidate, the folders that were tried, and Optional.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$AssetsPath,

        [Parameter(Mandatory)]
        [string]$Runtime,

        [AllowEmptyCollection()]
        [string[]]$OptionalPack = @(),

        [AllowEmptyCollection()]
        [string[]]$DotnetRoot = @(Get-DotnetRoot),

        [AllowEmptyCollection()]
        [AllowNull()]
        [AllowEmptyString()]
        [string[]]$PackageFolder = @($env:NUGET_PACKAGES, (Join-Path $HOME '.nuget/packages'))
    )

    if (-not (Test-Path -LiteralPath $AssetsPath -PathType Leaf))
    {
        throw "There is no restore output at $AssetsPath. Publish the project for $Runtime first."
    }
    $assets = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText(
            $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($AssetsPath))) -AsHashtable

    $targets = @($assets['targets'].Keys | Where-Object { $_ -cmatch "/$([regex]::Escape($Runtime))\z" })
    if ($targets.Count -eq 0)
    {
        throw "There is no target for $Runtime in $AssetsPath. Publish the project for this runtime identifier first."
    }

    $folders = @(@($assets['packageFolders'].Keys) + $PackageFolder |
            Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)
    $found = [ordered]@{}
    $add = {
        param([string]$Id, [string]$Version, [string]$Relative, [bool]$Optional)

        $key = "$Id $Version"
        if ($found.Contains($key))
        {
            return
        }
        $candidates = @(
            if ($Relative)
            {
                foreach ($folder in $folders) { Join-Path $folder $Relative }
            }
            foreach ($root in $DotnetRoot) { Join-Path $root "packs/$Id/$Version" }
        )
        $existing = $candidates |
            Where-Object { Test-Path -LiteralPath $_ -PathType Container } | Select-Object -First 1
        $found[$key] = [pscustomobject]@{
            Id = $Id
            Version = $Version
            Folder = $existing
            Candidate = $candidates
            Optional = $Optional
        }
    }

    foreach ($target in $targets)
    {
        foreach ($name in $assets['targets'][$target].Keys)
        {
            $library = $assets['libraries'][$name]
            if ($library['type'] -eq 'package')
            {
                $id, $version = $name.Split('/', 2)
                & $add $id $version $library['path'] $false
            }
        }
    }

    foreach ($framework in $assets['project']['frameworks'].Values)
    {
        foreach ($dependency in $framework['downloadDependencies'])
        {
            # The version is a range such as [1.0.0, 1.0.0], whose lower bound is the version that was downloaded
            $version = ($dependency['version'] -replace '[\[\]()\s]', '').Split(',')[0]
            & $add $dependency['name'] $version (Join-Path $dependency['name'].ToLowerInvariant() $version) $false
        }
    }

    $patterns = @(foreach ($list in $OptionalPack) { $list.Split(',').Trim() | Where-Object { $_ } })
    $packFolders = @(foreach ($root in $DotnetRoot)
        {
            $packs = Join-Path $root 'packs'
            if (Test-Path -LiteralPath $packs -PathType Container) { $packs }
        })
    foreach ($pattern in $patterns)
    {
        $versions = @(foreach ($packFolder in $packFolders)
            {
                foreach ($pack in Get-ChildItem -LiteralPath $packFolder -Directory -Filter $pattern)
                {
                    Get-ChildItem -LiteralPath $pack.FullName -Directory
                }
            })
        if ($versions.Count -eq 0)
        {
            Write-Warning "No installed pack matches '$pattern' in the packs folder of $($DotnetRoot -join ', ')."
        }
        foreach ($version in $versions)
        {
            & $add $version.Parent.Name $version.Name '' $true
        }
    }

    return [pscustomobject[]]@($found.Values)
}

Export-ModuleMember -Function Get-ThirdPartyAssetsPath, Get-ThirdPartyPackage
