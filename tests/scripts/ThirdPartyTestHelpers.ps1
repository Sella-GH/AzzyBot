# The fixtures that the tests of the third-party notices share: a package folder and a restore output.
# Dot-source it after TestHelpers.ps1 in the BeforeAll of a test file.
# Pester runs only *.Tests.ps1, so this file is not a test.

function script:New-PackageFolder
{
    <#
    .SYNOPSIS
    The folder of a package as a restore writes it, with a nuspec that holds the metadata and with the files.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$PackageRoot,
        [string]$Id,
        [string]$Version = '1.0.0',
        [string]$Metadata = '<license type="expression">MIT</license><copyright>(c) Example</copyright>',
        [hashtable]$File = @{}
    )

    $folder = Join-Path $PackageRoot "$($Id.ToLowerInvariant())/$Version"
    Set-RepositoryFile $folder "$($Id.ToLowerInvariant()).nuspec" "<?xml version=`"1.0`"?><package xmlns=`"http://schemas.microsoft.com/packaging/2013/05/nuspec.xsd`"><metadata><id>$Id</id>$Metadata</metadata></package>"
    foreach ($name in $File.Keys)
    {
        Set-RepositoryFile $folder $name $File[$name]
    }

    return $folder
}

function script:New-AssetsFile
{
    <#
    .SYNOPSIS
    Writes a restore output: Target maps each target to the packages of it as "id/version", Download holds name and version of the downloaded packs, and Project the libraries that are no packages.
    #>
    [CmdletBinding()]
    param(
        [string]$Path,
        [string]$PackageRoot,
        [System.Collections.IDictionary]$Target,
        [hashtable[]]$Download = @(),
        [string[]]$Project = @()
    )

    $targets = [ordered]@{}
    $libraries = [ordered]@{}
    foreach ($key in $Target.Keys)
    {
        $targets[$key] = [ordered]@{}
        foreach ($name in $Target[$key])
        {
            $targets[$key][$name] = @{}
            $type = if ($name -cin $Project) { 'project' } else { 'package' }
            $libraries[$name] = @{ type = $type; path = $name.ToLowerInvariant() }
        }
    }
    $assets = [ordered]@{
        targets = $targets
        libraries = $libraries
        packageFolders = @{ $PackageRoot = @{} }
        project = @{ frameworks = @{ 'net1' = @{ downloadDependencies = @($Download) } } }
    }
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path)
    $json = ConvertTo-Json -InputObject $assets -Depth 8
    [System.IO.File]::WriteAllText($Path, $json, [System.Text.UTF8Encoding]::new($false))
}
