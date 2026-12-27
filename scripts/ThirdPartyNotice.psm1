# The notices file of a publish: the packages of ThirdPartyPackage.psm1 grouped by the texts of ThirdPartyLicence.psm1, and the file that is written.
# docs/500-operations/070-third-party-notices.md describes it, and scripts/New-ThirdPartyNotice.ps1 is the command line.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ThirdPartyPackage.psm1')
Import-Module (Join-Path $PSScriptRoot 'ThirdPartyLicence.psm1')

$script:Rule = '=' * 78

function Get-ThirdPartyNoticeText
{
    <#
    .SYNOPSIS
    The text of the notices of packages.
    .DESCRIPTION
    Packages holds the results of Get-ThirdPartyPackage.
    Packages that share a text stand above one copy of it, and the order depends only on the names and the texts.
    Throws for a package that is not optional and has no folder or no licence information.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Text, with LF, TextCount, the number of licence texts, and Skipped, the optional packs that were left out.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Packages,

        [Parameter(Mandatory)]
        [string]$Product,

        [string]$ProductLicence = '',

        [Parameter(Mandatory)]
        [string]$LicenceDirectory
    )

    $sections = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.HashSet[string]]]::new(
        [System.StringComparer]::Ordinal)
    $skipped = [System.Collections.Generic.List[string]]::new()
    foreach ($item in $Packages)
    {
        $key = "$($item.Id) $($item.Version)"
        if (-not $item.Folder)
        {
            if ($item.Optional)
            {
                $skipped.Add($key)
                continue
            }
            throw "Package $key is not in any of: $($item.Candidate -join ', '). Publish the project again."
        }
        $licence = @{
            Id = $item.Id
            Version = $item.Version
            Folder = $item.Folder
            LicenceDirectory = $LicenceDirectory
        }
        $texts = @(Get-ThirdPartyLicenceText @licence)
        if ($texts.Count -eq 0)
        {
            if ($item.Optional)
            {
                $skipped.Add($key)
                continue
            }
            throw "Package $key has no licence information (no licence file, SPDX expression or licenseUrl) in $($item.Folder). Add its licence text as scripts/licences/packages/$($item.Id.ToLowerInvariant()).txt."
        }
        foreach ($text in $texts)
        {
            if (-not $sections.ContainsKey($text))
            {
                $sections[$text] = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            }
            $null = $sections[$text].Add($key)
        }
    }

    $entries = [System.Collections.Generic.SortedDictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($text in $sections.Keys)
    {
        $names = [string[]]@($sections[$text])
        [System.Array]::Sort($names, [System.StringComparer]::Ordinal)
        $entries[($names -join '|') + "`0" + $text] = [pscustomobject]@{ Names = $names; Text = $text }
    }

    $also = if ($ProductLicence) { 'also ' } else { '' }
    $introduction = "$ProductLicence This release ${also}contains or is built from the packages below, which are under their own licences. Packages that share a licence text are listed together above one copy of it."
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("$Product THIRD-PARTY NOTICES")
    $lines.Add('')
    # Lines of at most 88 characters, broken at spaces
    foreach ($match in [regex]::Matches($introduction, '\S.{0,87}(?!\S)|\S+'))
    {
        $lines.Add($match.Value)
    }
    $lines.Add('')
    foreach ($entry in $entries.Values)
    {
        $lines.Add($script:Rule)
        $lines.Add('Packages:')
        foreach ($name in $entry.Names)
        {
            $lines.Add("  $name")
        }
        $lines.Add($script:Rule)
        $lines.Add('')
        $lines.Add($entry.Text.TrimEnd("`n"))
        $lines.Add('')
    }

    return [pscustomobject]@{
        Text = ($lines -join "`n") + "`n"
        TextCount = $sections.Count
        Skipped = @($skipped | Sort-Object)
    }
}

function Export-ThirdPartyNotice
{
    <#
    .SYNOPSIS
    Writes the notices file of the publish of a project for a runtime identifier.
    .DESCRIPTION
    Project and Output are absolute or relative to the current location.
    LicenceDirectory is the folder with spdx/ and packages/, by default licences beside the scripts.
    The file is UTF-8 without a byte order mark and with LF.
    Nothing is written when a package fails.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, PackageCount, TextCount, the number of licence texts, and Skipped, the optional packs that were left out.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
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

        [AllowEmptyCollection()]
        [string[]]$OptionalPack = @(),

        [string]$LicenceDirectory = (Join-Path $PSScriptRoot 'licences')
    )

    $assets = Get-ThirdPartyAssetsPath -Project $Project
    $packages = @(Get-ThirdPartyPackage -AssetsPath $assets -Runtime $Runtime -OptionalPack $OptionalPack)
    $noticeRequest = @{
        Packages = $packages
        Product = $Product
        ProductLicence = $ProductLicence
        LicenceDirectory = $LicenceDirectory
    }
    $notice = Get-ThirdPartyNoticeText @noticeRequest

    $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path)
    [System.IO.File]::WriteAllText($path, $notice.Text, [System.Text.UTF8Encoding]::new($false))

    return [pscustomobject]@{
        Path = $path
        PackageCount = $packages.Count
        TextCount = $notice.TextCount
        Skipped = $notice.Skipped
    }
}

Export-ModuleMember -Function Get-ThirdPartyNoticeText, Export-ThirdPartyNotice
