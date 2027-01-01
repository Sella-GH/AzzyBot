# The verified download of a pinned archive or program and the unpacking or copy into a folder, such as the tool cache that the checkouts on a machine share, also in runs that install at the same time.
# docs/500-operations/030-local-check.md describes the local check that uses it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

Import-Module (Join-Path $PSScriptRoot 'LocalCheckStorage.psm1')

function Save-PinnedArchive
{
    <#
    .SYNOPSIS
    Downloads an archive to a file and throws when its SHA-256, or with -Sha512 its SHA-512, is not the expected one.
    .DESCRIPTION
    A failed download throws a WebException, which a step reports as a skip, and another hash throws the error ID ChecksumMismatch.
    DisplayName is the name of the tool in the message of a failed download.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Sha256')]
    param(
        [Parameter(Mandatory)]
        [string]$Uri,

        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory, ParameterSetName = 'Sha256')]
        [string]$Sha256,

        [Parameter(Mandatory, ParameterSetName = 'Sha512')]
        [string]$Sha512,

        [Parameter(Mandatory)]
        [string]$DisplayName
    )

    $previous = $ProgressPreference
    $ProgressPreference = 'SilentlyContinue'
    try
    {
        Invoke-WebRequest -Uri $Uri -OutFile $Path -ConnectionTimeoutSeconds 30 -OperationTimeoutSeconds 30
    }
    catch
    {
        throw [System.Net.WebException]::new("download of $DisplayName failed: $($_.Exception.Message)", $_.Exception)
    }
    finally
    {
        $ProgressPreference = $previous
    }

    $expected = if ($PSCmdlet.ParameterSetName -eq 'Sha512') { $Sha512 } else { $Sha256 }
    $actual = (Get-FileHash -Algorithm $PSCmdlet.ParameterSetName -LiteralPath $Path).Hash.ToLowerInvariant()
    if ($actual -ne $expected)
    {
        $exception = [System.IO.InvalidDataException]::new("checksum mismatch for $(Split-Path -Leaf $Path): expected $expected, got $actual")
        throw [System.Management.Automation.ErrorRecord]::new(
            $exception, 'ChecksumMismatch', [System.Management.Automation.ErrorCategory]::InvalidData, $Path)
    }
}

function Expand-PinnedArchive
{
    <#
    .SYNOPSIS
    Unpacks a zip completely, and of a tar.gz or tgz only the member, or everything with -WholeArchive, and copies any other download.
    .DESCRIPTION
    A download that is no such archive is the program itself.
    It is copied into Destination under the name of Member, and gets the executable bit where the system has one.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Destination,

        [Parameter(Mandatory)]
        [string]$Member,

        [switch]$WholeArchive
    )

    # The exit code of tar is checked by hand, with a message that names the archive
    $PSNativeCommandUseErrorActionPreference = $false
    if ($Path -cmatch '\.zip\z')
    {
        Expand-Archive -LiteralPath $Path -DestinationPath $Destination -Force
        return
    }
    if ($Path -cnotmatch '\.(tar\.gz|tgz)\z')
    {
        $program = Join-Path $Destination $Member
        $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $program)
        Copy-Item -LiteralPath $Path -Destination $program
        if (-not $IsWindows)
        {
            $full = (Resolve-Path -LiteralPath $program).ProviderPath
            $execute = [System.IO.UnixFileMode]'UserExecute, GroupExecute, OtherExecute'
            [System.IO.File]::SetUnixFileMode($full, [System.IO.File]::GetUnixFileMode($full) -bor $execute)
        }
        return
    }

    # The tar of Windows is used by its full path: GNU tar from Git for Windows reads a drive letter as a host name.
    $tar = if ($IsWindows) { Join-Path $env:SystemRoot 'System32/tar.exe' } else { 'tar' }
    [string[]]$members = if ($WholeArchive) { @() } else { $Member }
    & $tar -xzf $Path -C $Destination @members
    if ($LASTEXITCODE -ne 0) { throw "tar failed for $(Split-Path -Leaf $Path)" }
}

function Move-StagedTool
{
    <#
    .SYNOPSIS
    Moves an unpacked archive into its folder, unless another run has filled that folder in the meantime.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Staging,

        [Parameter(Mandatory)]
        [string]$Destination,

        [Parameter(Mandatory)]
        [string]$Executable
    )

    for ($attempt = 1; $attempt -le 2; $attempt++)
    {
        try
        {
            # Move-Item would move into a folder that exists, and this call fails instead
            [System.IO.Directory]::Move($Staging, $Destination)
            return
        }
        catch [System.IO.IOException]
        {
            if (Test-Path -LiteralPath (Join-Path $Destination $Executable) -PathType Leaf) { return }
            if ($attempt -eq 2) { throw }
            # A folder without the executable is of no use to anybody
            Remove-Item -LiteralPath $Destination -Recurse -Force -ErrorAction Continue
        }
    }
}

function Install-PinnedFolder
{
    <#
    .SYNOPSIS
    The path of a file in a folder of a pinned download, downloading, checking the SHA-256 and unpacking the archive when the folder lacks that file.
    .DESCRIPTION
    A zip is unpacked completely, and from a tar.gz or tgz only the member Executable is taken, or the whole archive with -WholeArchive.
    A download that is no such archive is copied into the folder as Executable.
    The archive is unpacked into a folder of its own beside Destination, which it becomes when the unpacking is complete, so a failed run leaves no half-filled folder.
    When another run has filled Destination in the meantime, its copy is used.
    Executable is the file that a complete folder holds, such as the program of a tool or the manifest of a module.
    Exclude holds the names of files and folders at the top of the archive that stay out of Destination.
    They are names and no patterns.
    DisplayName names the download in the message of a failed one.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Destination,

        [Parameter(Mandatory)]
        [string]$Executable,

        [Parameter(Mandatory)]
        [string]$Archive,

        [Parameter(Mandatory)]
        [string]$Uri,

        [Parameter(Mandatory)]
        [string]$Sha256,

        [Parameter(Mandatory)]
        [string]$DownloadDirectory,

        [Parameter(Mandatory)]
        [string]$DisplayName,

        [switch]$WholeArchive,

        [string[]]$Exclude = @()
    )

    $installed = Join-Path $Destination $Executable
    if (Test-Path -LiteralPath $installed -PathType Leaf) { return $installed }

    # The name can stand in a folder of the publisher, such as win-x64/node.exe
    $download = Join-Path $DownloadDirectory (Split-Path -Leaf $Archive)
    Save-PinnedArchive -Uri $Uri -Path $download -Sha256 $Sha256 -DisplayName $DisplayName

    $staging = "$Destination.partial-$([guid]::NewGuid().ToString('N'))"
    try
    {
        $null = New-Item -ItemType Directory -Force -Path $staging
        Expand-PinnedArchive -Path $download -Destination $staging -Member $Executable -WholeArchive:$WholeArchive
        Get-ChildItem -LiteralPath $staging -Force | Where-Object { $_.Name -in $Exclude } | Remove-Item -Recurse -Force
        if (-not (Test-Path -LiteralPath (Join-Path $staging $Executable) -PathType Leaf)) { throw "$Archive holds no $Executable" }
        Move-StagedTool -Staging $staging -Destination $Destination -Executable $Executable
    }
    finally
    {
        if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction Continue }
    }

    return $installed
}

function Install-PinnedArchive
{
    <#
    .SYNOPSIS
    The path of a pinned tool from the cache, downloading, checking the SHA-256 and unpacking its archive when the cache has no copy yet.
    .DESCRIPTION
    The cache folder is filled as Install-PinnedFolder fills a folder.
    The name of the cache folder holds the start of the SHA-256, so a corrected checksum downloads the tool again.
    DisplayName is the name of the tool in the message of a failed download.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Tool,

        [Parameter(Mandatory)]
        [string]$Version,

        [Parameter(Mandatory)]
        [string]$Executable,

        [Parameter(Mandatory)]
        [string]$Archive,

        [Parameter(Mandatory)]
        [string]$Uri,

        [Parameter(Mandatory)]
        [string]$Sha256,

        [Parameter(Mandatory)]
        [string]$DownloadDirectory,

        [string]$DisplayName = $Tool,

        [switch]$WholeArchive
    )

    $cache = Join-Path (Get-LocalCheckToolDirectory) "$Tool/$Version-$($Sha256.Substring(0, 16).ToLowerInvariant())"
    $folder = @{
        Destination = $cache
        Executable = $Executable
        Archive = $Archive
        Uri = $Uri
        Sha256 = $Sha256
        DownloadDirectory = $DownloadDirectory
        DisplayName = "$DisplayName $Version"
        WholeArchive = $WholeArchive
    }

    return Install-PinnedFolder @folder
}

Export-ModuleMember -Function Save-PinnedArchive, Install-PinnedFolder, Install-PinnedArchive
