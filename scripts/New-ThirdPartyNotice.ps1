#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Writes the notices of the NuGet packages that a publish holds, with their licence texts.

.DESCRIPTION
Reads project.assets.json, which the restore of the publish writes, and takes the packages of the target of the runtime identifier and the runtime and compiler packs that the publish downloaded.
Run it after the publish, once for each runtime identifier.
Exit code 0 when the file is written, 1 when it is not, for example without a restore output or when a package has no licence text.
docs/500-operations/070-third-party-notices.md describes where the texts come from and how to add one.

.PARAMETER Project
The path of the project file that was published.

.PARAMETER Runtime
The runtime identifier of the publish, such as win-x64.

.PARAMETER Output
The path of the file to write.
Its folder is made when it is missing.

.PARAMETER Product
The name of the product in the heading of the file.

.PARAMETER ProductLicence
The sentence about the licence of the product itself, which stands before the introduction.
None by default.

.PARAMETER OptionalPack
Names of packs below the packs folder of a dotnet root or of ~/.dotnet, with the wildcards * and ?, such as those of a workload, which are included when they are installed.
One that finds no pack gives a warning.
None by default.
Commas separate several wildcards.

.EXAMPLE
pwsh scripts/New-ThirdPartyNotice.ps1 -Project src/App/App.csproj -Runtime win-x64 -Output artifacts/notices/THIRD-PARTY-NOTICES.txt -Product 'Example App' -ProductLicence 'Example App itself is under the MIT Licence (see LICENSE.txt).'
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory)]
    [string]$Project,

    [Parameter(Mandatory)]
    [string]$Runtime,

    [Parameter(Mandatory)]
    [string]$Output,

    [Parameter(Mandatory)]
    [string]$Product,

    [string]$ProductLicence = '',

    [string[]]$OptionalPack = @()
)

# This stands first because the runtime reads the limit once, when the process runs its first pattern.
# A pattern that a text from outside keeps busy for longer then ends with an error, so the run fails and never passes.
[System.AppContext]::SetData('REGEX_DEFAULT_MATCH_TIMEOUT', [timespan]::FromSeconds(1))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ThirdPartyNotice.psm1')

try
{
    $export = @{
        Project = $Project
        Runtime = $Runtime
        Output = $Output
        Product = $Product
        ProductLicence = $ProductLicence
        OptionalPack = $OptionalPack
    }
    $result = Export-ThirdPartyNotice @export
}
catch
{
    # Whatever failed, there is no file of the notices, so the build that asked for it must stop
    Write-Host "Failed: $($_.Exception.Message)"
    exit 1
}

foreach ($name in $result.Skipped)
{
    Write-Warning "No licence information for the optional pack $name. It is left out."
}
Write-Host "$($result.PackageCount) packages and $($result.TextCount) licence texts are in $($result.Path)."
exit 0
