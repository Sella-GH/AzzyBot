# The licence texts of one NuGet package, from its folder and from the texts in scripts/licences/, in a fixed order of preference.
# docs/500-operations/070-third-party-notices.md describes the order.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The names of the files in the folder of a package that hold its licence, and of those that hold the notices of what it contains itself
$script:LicenceFile = '^(licen[cs]e|copying)'
$script:NoticeFile = '^(notice|third[-_ ]?party[-_ ]?notices?)'

# The characters that an id of a package can have
$script:PackageId = '^[\w.-]+\z'

# The address that NuGet writes for a licence that is a file of the package, which says nothing about the licence
$script:NoAddress = 'https://aka.ms/deprecateLicenseUrl'

function ConvertTo-LicenceText
{
    <#
    .SYNOPSIS
    A text with LF, no byte order mark, no blanks at the end of a line and one line end at its end, so that equal texts compare as equal.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $lines = @(foreach ($line in $Text.TrimStart([char]0xFEFF) -split "`r?`n") { $line.TrimEnd() })

    return (($lines -join "`n").Trim("`n")) + "`n"
}

function Get-PackageLicence
{
    <#
    .SYNOPSIS
    The licence of a package itself: Text, its texts, and File, the files of the package that they come from.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Id,

        [Parameter(Mandatory)]
        [string]$Version,

        [Parameter(Mandatory)]
        [string]$Folder,

        [Parameter(Mandatory)]
        [string]$LicenceDirectory
    )

    # The id comes from the restore output and becomes a part of a path
    if ($Id -cnotmatch $script:PackageId)
    {
        throw "Package '$Id' $Version has an id with a character that no package id has."
    }

    $nuspec = [System.Xml.XmlDocument]::new()
    $nuspecFile = Get-ChildItem -LiteralPath $Folder -File -Filter '*.nuspec' | Select-Object -First 1
    if ($nuspecFile)
    {
        $nuspec.Load($nuspecFile.FullName)
    }
    $node = { param([string]$Name) $nuspec.SelectSingleNode("/*[local-name()='package']/*[local-name()='metadata']/*[local-name()='$Name']") }
    $value = { param([string]$Name) $found = & $node $Name; if ($found) { $found.InnerText.Trim() } }

    $files = [System.Collections.Generic.List[string]]::new()
    foreach ($file in Get-ChildItem -LiteralPath $Folder -File | Where-Object { $_.Name -match $script:LicenceFile })
    {
        $files.Add($file.FullName)
    }
    $expression = ''
    $licence = & $node 'license'
    if ($licence)
    {
        $type = $licence.GetAttribute('type')
        if ($type -eq 'expression')
        {
            $expression = $licence.InnerText.Trim()
        }
        elseif ($type -eq 'file')
        {
            $named = [System.IO.Path]::GetFullPath((Join-Path $Folder ($licence.InnerText.Trim() -replace '\\', '/')))
            # The name comes from the package, and its text goes into the notices
            if ([System.IO.Path]::GetRelativePath($Folder, $named) -cmatch '^\.\.([\\/]|\z)')
            {
                throw "Package $Id $Version names the licence file '$($licence.InnerText.Trim())', which is outside the folder of the package."
            }
            if ((Test-Path -LiteralPath $named -PathType Leaf) -and -not $files.Contains($named))
            {
                $files.Add($named)
            }
        }
    }

    if ($files.Count -gt 0)
    {
        $texts = @(
            foreach ($licenceFile in $files) { ConvertTo-LicenceText -Text ([System.IO.File]::ReadAllText($licenceFile)) })

        return [pscustomobject]@{ Text = $texts; File = @($files) }
    }

    if ($expression)
    {
        # The expression comes from the package and becomes a part of a path
        if ($expression -cnotmatch '^[A-Za-z0-9.+() -]+\z')
        {
            throw "Package $Id $Version names the licence expression '$expression', which holds a character that no SPDX expression has."
        }
        $spdx = Join-Path $LicenceDirectory "spdx/$expression.txt"
        if (-not (Test-Path -LiteralPath $spdx -PathType Leaf))
        {
            throw "Package $Id $Version is licensed under '$expression'. Add the text of that licence as scripts/licences/spdx/$expression.txt."
        }
        $copyright = & $value 'copyright'
        if (-not $copyright)
        {
            $copyright = "Copyright (c) $(& $value 'authors')"
        }
        $body = [System.IO.File]::ReadAllText($spdx)
        # The MIT text starts with its title and the copyright line follows it.
        # Every other text gets the line in front
        if ($body -cmatch '^MIT License')
        {
            $body = $body -replace '^MIT License\r?\n', ("MIT License`n`n$($copyright.Replace('$', '$$'))`n")
        }
        else
        {
            $body = "$copyright`n`n$body"
        }

        return [pscustomobject]@{ Text = @(ConvertTo-LicenceText -Text $body); File = @() }
    }

    $kept = Join-Path $LicenceDirectory "packages/$($Id.ToLowerInvariant()).txt"
    if (Test-Path -LiteralPath $kept -PathType Leaf)
    {
        return [pscustomobject]@{
            Text = @(ConvertTo-LicenceText -Text ([System.IO.File]::ReadAllText($kept)))
            File = @()
        }
    }

    $address = & $value 'licenseUrl'
    if ($address -and $address -ne $script:NoAddress)
    {
        return [pscustomobject]@{
            Text = @(ConvertTo-LicenceText -Text "No licence file ships in the package. Its licence is published at:`n$address")
            File = @()
        }
    }
}

function Get-ThirdPartyLicenceText
{
    <#
    .SYNOPSIS
    The licence texts of one package and the notices that it ships, or nothing when nothing names its licence.
    .DESCRIPTION
    The first of these that exists is the licence: the licence files of the package folder with the file that the nuspec names,
    the text of the SPDX expression of the nuspec from licences/spdx/ with the copyright of the nuspec,
    the text of the package from licences/packages/, and the address of the licence that the nuspec names.
    The notices files of the package follow it and never take its place, because they hold the licences of others.
    Throws for an id with a character that no package id has.
    Throws when the nuspec names an expression whose text is missing or that holds another character than an SPDX expression has, and when it names a licence file outside the folder.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Id,

        [Parameter(Mandatory)]
        [string]$Version,

        [Parameter(Mandatory)]
        [string]$Folder,

        [Parameter(Mandatory)]
        [string]$LicenceDirectory
    )

    $Folder = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Folder)
    $LicenceDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LicenceDirectory)
    $licence = Get-PackageLicence -Id $Id -Version $Version -Folder $Folder -LicenceDirectory $LicenceDirectory
    if (-not $licence)
    {
        return
    }

    $notices = @(Get-ChildItem -LiteralPath $Folder -File |
            Where-Object { $_.Name -match $script:NoticeFile -and $_.FullName -notin $licence.File })

    return [string[]]@(
        $licence.Text
        foreach ($notice in $notices) { ConvertTo-LicenceText -Text ([System.IO.File]::ReadAllText($notice.FullName)) })
}

Export-ModuleMember -Function Get-ThirdPartyLicenceText
