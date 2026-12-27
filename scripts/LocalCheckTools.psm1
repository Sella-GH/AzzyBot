# The pinned tools: the pins of the general file, of the profiles and of the project, and each tool resolved from PATH, the cache or a verified download.
# docs/500-operations/030-local-check.md describes the files and the tools.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

Import-Module (Join-Path $PSScriptRoot 'LocalCheckStorage.psm1')
Import-Module (Join-Path $PSScriptRoot 'PinnedArchive.psm1')

# A test sets these two to files of its own
$script:GeneralPinPath = Join-Path $PSScriptRoot 'tool-pins.json'
$script:ProjectPinPath = Join-Path $PSScriptRoot 'tool-pins-project.json'

function Get-ProfilePinPath
{
    <#
    .SYNOPSIS
    The pin files of the profiles, tool-pins-<profile>.json beside the general file, sorted. A repository without such a profile has none.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param()

    return [string[]]@(
        Get-ChildItem -LiteralPath (Split-Path -Parent $script:GeneralPinPath) -Filter 'tool-pins-*.json' -File |
            Where-Object { $_.Name -cne 'tool-pins-project.json' -and $_.FullName -cne $script:GeneralPinPath } |
            Sort-Object -Property Name -Culture 'en-US' |
            ForEach-Object { $_.FullName })
}

function Get-ToolPinTable
{
    <#
    .SYNOPSIS
    Every pin of all files by the name of its tool: Name, Path of the file that holds it, Shared and Pin, the entry as the file has it.
    .DESCRIPTION
    A key that starts with $ is a comment.
    A tool in two files throws the error ID ToolPinDuplicate, because no file overrides another.
    #>
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    [CmdletBinding()]
    param()

    $table = [ordered]@{}
    foreach ($path in @($script:GeneralPinPath) + @(Get-ProfilePinPath) + @($script:ProjectPinPath))
    {
        $own = $path -eq $script:ProjectPinPath
        if ($own -and -not (Test-Path -LiteralPath $path)) { continue }

        $data = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json
        foreach ($property in $data.PSObject.Properties)
        {
            $name = $property.Name
            if ($name -cmatch '^\$') { continue }
            if ($table.Contains($name))
            {
                $message = "the tool $name is pinned in both $(Split-Path -Leaf $table[$name].Path) and $(Split-Path -Leaf $path). Remove one of the two pins"
                throw [System.Management.Automation.ErrorRecord]::new(
                    [System.IO.InvalidDataException]::new($message), 'ToolPinDuplicate',
                    [System.Management.Automation.ErrorCategory]::InvalidData, $name)
            }
            $table[$name] = [pscustomobject]@{
                Name = $name
                Path = $path
                Shared = -not $own
                Pin = $property.Value
            }
        }
    }

    return $table
}

function Get-ToolPinName
{
    <#
    .SYNOPSIS
    The names of all pinned tools of all files, sorted.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param()

    return [string[]]@((Get-ToolPinTable).Keys | Sort-Object -Culture 'en-US')
}

function Get-ToolPinLocation
{
    <#
    .SYNOPSIS
    Where a tool is pinned.
    .DESCRIPTION
    A name that is no pinned tool throws the error ID ToolUnknown.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name as the file spells it, Path of the file and Shared, which is false only for the file of the project.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    $table = Get-ToolPinTable
    if (-not $table.Contains($Name))
    {
        $exception = [System.ArgumentException]::new("no pinned tool is called '$Name'. The tools are $(($table.Keys | Sort-Object) -join ', ')")
        throw [System.Management.Automation.ErrorRecord]::new(
            $exception, 'ToolUnknown', [System.Management.Automation.ErrorCategory]::InvalidArgument, $Name)
    }

    return $table[$Name] | Select-Object -Property Name, Path, Shared
}

function Get-ToolPin
{
    <#
    .SYNOPSIS
    The pin of one tool, as its file has it.
    .DESCRIPTION
    A name that is no pinned tool throws the error ID ToolUnknown.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with version and, as the tool needs them, repository, tag, line, download, checksums, onPath, versionArguments, versionPattern, archives, wholeArchive and module.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    $location = Get-ToolPinLocation -Name $Name

    return (Get-ToolPinTable)[$location.Name].Pin
}

function Get-ToolArchive
{
    <#
    .SYNOPSIS
    The archives of a version of a tool, one for each platform that the pin has.
    .DESCRIPTION
    A pin without archives gives none.
    The archives come from the release on GitHub, or from the address under download where the publisher has a server of its own.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Platform, Name, the file name of the archive, and Uri, the address of the download.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Tool,

        [Parameter(Mandatory)]
        [string]$Version
    )

    $pin = Get-ToolPin -Name $Tool
    if (-not $pin.PSObject.Properties['archives']) { return }

    $source = if ($pin.PSObject.Properties['download']) { $pin.download -f $Version }
    else { "https://github.com/$($pin.repository)/releases/download/$($pin.tag -f $Version)" }
    foreach ($entry in $pin.archives.PSObject.Properties)
    {
        $name = $entry.Value.name -f $Version
        [pscustomobject]@{ Platform = $entry.Name; Name = $name; Uri = "$source/$name" }
    }
}

function Get-ModulePackageUri
{
    <#
    .SYNOPSIS
    The address of the package of a module version in the PowerShell Gallery.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$Version
    )

    return "https://www.powershellgallery.com/api/v2/package/$Name/$Version"
}

function Get-ToolPlatform
{
    <#
    .SYNOPSIS
    The platform of the pinned downloads as the runtime identifier of the operating system and its architecture (win-x64, linux-arm64, osx-arm64 and so on), or $null on a platform that no pin covers.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    $system = if ($IsWindows) { 'win' } elseif ($IsMacOS) { 'osx' } elseif ($IsLinux) { 'linux' } else { $null }
    $architecture = switch ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture)
    {
        ([System.Runtime.InteropServices.Architecture]::X64) { 'x64' }
        ([System.Runtime.InteropServices.Architecture]::Arm64) { 'arm64' }
        default { $null }
    }
    if ($system -and $architecture) { return "$system-$architecture" }
    return $null
}

function Install-PinnedTool
{
    <#
    .SYNOPSIS
    The path of a pinned tool: from PATH when a line of its version output matches, else from the cache, else a verified download of the archive of this platform.
    .DESCRIPTION
    A pin with onPath false is never looked for on PATH, because a program of that name there can be something else, such as a wrapper that downloads a copy of its own.
    A platform without a pinned download throws a NotSupportedException and a failed download a WebException, which a step reports as a skip.
    An archive whose SHA-256 is not the pinned one throws the error ID ChecksumMismatch.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    # A program on PATH that fails to name its version is not the pinned one, and the download goes on
    $PSNativeCommandUseErrorActionPreference = $false
    $location = Get-ToolPinLocation -Name $Name
    $pin = Get-ToolPin -Name $location.Name
    $tool = $location.Name
    $version = $pin.version
    $file = Split-Path -Leaf $location.Path
    $searched = -not $pin.PSObject.Properties['onPath'] -or $pin.onPath
    if ($searched -and (-not $pin.PSObject.Properties['versionArguments'] -or -not $pin.PSObject.Properties['versionPattern']))
    {
        throw [System.IO.InvalidDataException]::new("scripts/$file has no versionArguments and versionPattern for $tool, so it names no program to run")
    }

    # A function or an alias of the same name, such as one of a profile, is no program
    $onPath = if ($searched)
    {
        Get-Command $tool -CommandType Application, ExternalScript -ErrorAction SilentlyContinue |
            Select-Object -First 1
    }
    if ($onPath)
    {
        $arguments = [string[]]@($pin.versionArguments)
        if (@(& $onPath.Source @arguments) -match ($pin.versionPattern -f [regex]::Escape($version)))
        {
            return $onPath.Source
        }
    }

    $platform = Get-ToolPlatform
    $archive = Get-ToolArchive -Tool $tool -Version $version | Where-Object { $_.Platform -eq $platform }
    if (-not $archive)
    {
        throw [System.NotSupportedException]::new("no pinned download for this platform. Install $tool $version on PATH")
    }
    $entry = $pin.archives.$platform
    if (-not $entry.PSObject.Properties['sha256'])
    {
        throw [System.IO.InvalidDataException]::new("scripts/$file has no SHA-256 of $tool for $platform")
    }
    $executable = if ($entry.PSObject.Properties['member']) { $entry.member -f $version }
    elseif ($platform -cmatch '^win-') { "$tool.exe" }
    else { $tool }
    $wholeArchive = [bool]($pin.PSObject.Properties['wholeArchive'] -and $pin.wholeArchive)

    # An archive can be large, so it goes to the work folder and is deleted after the extraction
    $download = Join-Path (Initialize-LocalCheckWorkDirectory) "local-check-$tool-$([guid]::NewGuid().ToString('N'))"
    $null = New-Item -ItemType Directory -Force -Path $download
    try
    {
        $install = @{
            Tool = $tool
            Version = $version
            Executable = $executable
            Archive = $archive.Name
            Uri = $archive.Uri
            Sha256 = $entry.sha256
            DownloadDirectory = $download
            WholeArchive = $wholeArchive
        }
        return Install-PinnedArchive @install
    }
    finally
    {
        Remove-Item -LiteralPath $download -Recurse -Force -ErrorAction Continue
    }
}

Export-ModuleMember -Function Get-ToolPin, Get-ToolPinName, Get-ToolPinLocation, Get-ToolArchive, Get-ModulePackageUri,
Get-ToolPlatform, Install-PinnedTool
