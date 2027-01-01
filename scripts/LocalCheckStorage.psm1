# Where the local check keeps its logs, its tools and its work folders: the folders of the system, or the folder that LOCAL_CHECK_ROOT names.
# The checkouts on a machine share them, and docs/500-operations/030-local-check.md describes the variable.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:KeptLogs = 20
$script:KeptLogAge = [timespan]::FromDays(1)

function Initialize-LocalCheckStorageRoot
{
    <#
    .SYNOPSIS
    The folder that LOCAL_CHECK_ROOT names, created when it is missing, or $null when the variable is unset or empty.
    .DESCRIPTION
    A value that is not an absolute path of a writable folder throws, because a silent fallback would fill the drive that the variable is there to spare.
    A value with a wildcard character throws too, because the commands that take a path would read it as a pattern and find nothing.
    No other code reads the variable.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    $value = $env:LOCAL_CHECK_ROOT
    if ([string]::IsNullOrEmpty($value)) { return $null }

    $advice = 'Set it to the absolute path of a writable folder, or remove it to use the default folders.'
    if (-not [System.IO.Path]::IsPathFullyQualified($value))
    {
        throw "LOCAL_CHECK_ROOT is '$value', which is not an absolute path. $advice"
    }
    if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($value))
    {
        throw "LOCAL_CHECK_ROOT is '$value', which holds a wildcard character (*, ?, [ or ]). $advice"
    }

    try
    {
        $null = [System.IO.Directory]::CreateDirectory($value)
        $probe = [System.IO.Path]::Combine($value, "write-test-$([guid]::NewGuid().ToString('N'))")
        [System.IO.File]::Create($probe, 1, [System.IO.FileOptions]::DeleteOnClose).Dispose()
    }
    catch
    {
        throw [System.InvalidOperationException]::new(
            "LOCAL_CHECK_ROOT is '$value', where the local check cannot write: $($_.Exception.GetBaseException().Message) $advice",
            $_.Exception)
    }

    return $value
}

function Get-LocalCheckToolDirectory
{
    <#
    .SYNOPSIS
    The folder of the tool cache: tools under LOCAL_CHECK_ROOT, or without the variable %LOCALAPPDATA%\local-check\tools on Windows and ~/.cache/local-check/tools elsewhere.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    $root = Initialize-LocalCheckStorageRoot
    if ($root) { return Join-Path $root 'tools' }
    if ($IsWindows) { return Join-Path $env:LOCALAPPDATA 'local-check/tools' }

    return Join-Path $HOME '.cache/local-check/tools'
}

function Initialize-LocalCheckWorkDirectory
{
    <#
    .SYNOPSIS
    The existing folder for large temporary files: work under LOCAL_CHECK_ROOT, or the temporary folder of the system without the variable.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    $root = Initialize-LocalCheckStorageRoot
    if (-not $root) { return [System.IO.Path]::GetTempPath() }

    return [System.IO.Directory]::CreateDirectory((Join-Path $root 'work')).FullName
}

function New-LocalCheckLogDirectory
{
    <#
    .SYNOPSIS
    A new log folder for one run of a repository: under logs of LOCAL_CHECK_ROOT, where it also removes old log folders of that repository, or in the temporary folder of the system without the variable.
    .PARAMETER Name
    The name of the repository, which starts the name of the folder.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    $time = '{0:yyyyMMdd-HHmmss}' -f [System.TimeProvider]::System.GetLocalNow()
    $root = Initialize-LocalCheckStorageRoot
    if (-not $root)
    {
        return [System.IO.Directory]::CreateTempSubdirectory("local-check-$Name-$time-").FullName
    }

    # The random part keeps runs apart that start in the same second
    $logs = Join-Path $root 'logs'
    $directory = New-Item -ItemType Directory -Path (Join-Path $logs "$Name-$time-$([guid]::NewGuid().ToString('N').Substring(0, 8))")
    Remove-OldLocalCheckLog -Path $logs -Name $Name

    return $directory.FullName
}

function Remove-OldLocalCheckLog
{
    <#
    .SYNOPSIS
    Removes the log folders of one repository under Path beyond its newest 20, but none that changed within the last day, whose run may still be going, and nothing whose name is not one of its log folders.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $limit = [System.TimeProvider]::System.GetUtcNow() - $script:KeptLogAge
    # Two repositories may differ only in capital letters
    $pattern = '^' + [regex]::Escape($Name) + '-[0-9]{8}-[0-9]{6}-[0-9a-f]{8}\z'
    # A folder that a parallel run removes first, or that has a file open, must not fail this run, and the next run tries again
    Get-ChildItem -LiteralPath $Path -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -cmatch $pattern } |
        Sort-Object -Property LastWriteTimeUtc -Descending |
        Select-Object -Skip $script:KeptLogs |
        Where-Object { [System.DateTimeOffset]$_.LastWriteTimeUtc -lt $limit } |
        Remove-Item -Recurse -Force -ErrorAction Continue
}

Export-ModuleMember -Function Initialize-LocalCheckStorageRoot, Get-LocalCheckToolDirectory,
Initialize-LocalCheckWorkDirectory, New-LocalCheckLogDirectory
