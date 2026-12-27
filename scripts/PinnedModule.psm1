# The pinned PowerShell modules of the checks: the tool pins name the version and the SHA-256 of each, and a missing one is downloaded from the PowerShell Gallery.
# docs/500-operations/020-powershell-check.md describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckStorage.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTools.psm1')
Import-Module (Join-Path $PSScriptRoot 'PinnedArchive.psm1')

function Get-PinnedModuleVersion
{
    <#
    .SYNOPSIS
    The pinned version of a module, from the tool pins.
    .DESCRIPTION
    A module without a pin throws the error ID ToolUnknown.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    return [string](Get-ToolPin -Name $Name).version
}

function Get-UserModuleDirectory
{
    <#
    .SYNOPSIS
    The folder of the modules of the current user, as PowerShell itself looks for them.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    return [System.Management.Automation.ModuleIntrinsics]::GetPSModulePath('User')
}

function Install-PinnedModule
{
    <#
    .SYNOPSIS
    Makes sure that the pinned version of a module is installed, and downloads it into the module folder of the current user when it is not.
    .DESCRIPTION
    The package comes from the PowerShell Gallery as a file, and its SHA-256 has to be the pinned one.
    A failed download throws a WebException, which a step reports as a skip, and another SHA-256 throws the error ID ChecksumMismatch.
    A pin without the name and the SHA-256 of its module throws an InvalidDataException.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    $version = Get-PinnedModuleVersion -Name $Name
    $wanted = @{ ModuleName = $Name; RequiredVersion = $version }
    if (Get-Module -ListAvailable -FullyQualifiedName $wanted)
    {
        return
    }

    $pin = Get-ToolPin -Name $Name
    $module = if ($pin.PSObject.Properties['module']) { $pin.module }
    if (-not $module -or -not $module.PSObject.Properties['name'] -or -not $module.PSObject.Properties['sha256'])
    {
        $file = Split-Path -Leaf (Get-ToolPinLocation -Name $Name).Path
        throw [System.IO.InvalidDataException]::new("scripts/$file has no module with a name and a SHA-256 for $Name")
    }

    $gallery = $module.name
    $folder = Join-Path (Get-UserModuleDirectory) "$gallery/$version"
    $download = Join-Path (Initialize-LocalCheckWorkDirectory) "local-check-$gallery-$([guid]::NewGuid().ToString('N'))"
    $null = New-Item -ItemType Directory -Force -Path $download
    try
    {
        $package = @{
            Destination = $folder
            Executable = "$gallery.psd1"
            Archive = "$gallery.$version.zip"
            Uri = Get-ModulePackageUri -Name $gallery -Version $version
            Sha256 = $module.sha256
            DownloadDirectory = $download
            DisplayName = "$gallery $version"
            # What the package format adds to the files of the module
            Exclude = '_rels', 'package', '[Content_Types].xml', "$gallery.nuspec"
        }
        $null = Install-PinnedFolder @package
    }
    finally
    {
        Remove-Item -LiteralPath $download -Recurse -Force -ErrorAction Continue
    }

    if (-not (Get-Module -ListAvailable -FullyQualifiedName $wanted))
    {
        throw [System.InvalidOperationException]::new("$gallery $version is in $folder, but PowerShell does not find it there. Check the folder and PSModulePath")
    }
}

Export-ModuleMember -Function Get-PinnedModuleVersion, Install-PinnedModule
