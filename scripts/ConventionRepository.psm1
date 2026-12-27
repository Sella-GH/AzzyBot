# The git and file access of the conventions check: the usage error that ends a run, git, the lines of a file and the paths of a checkout.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')

$script:UsageErrorId = 'ConventionUsage'
$script:MaximumBytes = 5MB
$script:SkippedPath = [regex]::new(
    '(?:(?:^|/)(?:obj|bin|node_modules|\.git)/|\.Designer\.cs$|\.lock$|\.min\.(?:js|css)$|(?:^|/)(?:package-lock\.json|packages\.lock\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb|Cargo\.lock|poetry\.lock|composer\.lock)$)',
    'IgnoreCase')
$script:BinaryExtension = @(
    '.png', '.jpg', '.jpeg', '.gif', '.ico', '.webp', '.bmp', '.zip', '.7z', '.gz', '.tgz', '.dll', '.exe', '.pdb',
    '.nupkg', '.woff', '.woff2', '.ttf', '.otf', '.mp3', '.mp4', '.wav', '.ogg', '.pfx', '.snk', '.db', '.sqlite',
    '.pdf', '.bin', '.dds', '.fbx', '.psd')

function Stop-ConventionRun
{
    <#
    .SYNOPSIS
    Ends the run as a usage or git error, which the script reports with exit code 2.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Message,

        [AllowNull()]
        [System.Exception]$InnerException = $null
    )

    $record = [System.Management.Automation.ErrorRecord]::new(
        [System.InvalidOperationException]::new($Message, $InnerException),
        $script:UsageErrorId,
        [System.Management.Automation.ErrorCategory]::InvalidArgument,
        $null)
    throw $record
}

function Invoke-ConventionGit
{
    <#
    .SYNOPSIS
    Runs git in a directory with unquoted paths and ends the run when git cannot be started.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with ExitCode, Output, Error and Lines, the non-empty lines of both streams.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string[]]$ArgumentList
    )

    try
    {
        return Invoke-Git -Path $Root -ArgumentList $ArgumentList -OnFailure Result -UnquotedPaths
    }
    catch [System.ComponentModel.Win32Exception]
    {
        Stop-ConventionRun -Message "git could not be started: $($_.Exception.Message)" -InnerException $_.Exception
    }
}

function Read-ConventionLine
{
    <#
    .SYNOPSIS
    The lines of a text file, from the working tree or the index, or $null for a file that is binary, too large, missing or skipped as generated.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, the lines of the file.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$RelativePath,

        [switch]$Staged
    )

    if ($script:SkippedPath.IsMatch($RelativePath) -or
        ([System.IO.Path]::GetExtension($RelativePath).ToLowerInvariant() -in $script:BinaryExtension))
    {
        return $null
    }

    if ($Staged)
    {
        $blob = Invoke-ConventionGit -Root $Root -ArgumentList @('show', ":0:$RelativePath")
        if ($blob.ExitCode -ne 0)
        {
            return $null
        }
        $text = $blob.Output
    }
    else
    {
        $full = Join-Path $Root $RelativePath
        $info = [System.IO.FileInfo]::new($full)
        if (-not $info.Exists -or $info.Length -gt $script:MaximumBytes)
        {
            return $null
        }
        $text = [System.IO.File]::ReadAllText($full, [System.Text.Encoding]::UTF8)
    }

    if ($text.Contains([char]0) -or $text.Length -gt $script:MaximumBytes)
    {
        return $null
    }

    $lines = [System.Collections.Generic.List[string]]::new([string[]]($text -split "`r?`n"))
    if ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq '')
    {
        $lines.RemoveAt($lines.Count - 1)
    }

    # An empty file has no lines, which a list returned by itself could not tell from a file that is not read
    return [pscustomobject]@{ Line = $lines.ToArray() }
}

function Get-ConventionFile
{
    <#
    .SYNOPSIS
    The repository-relative paths of the tracked files and of the untracked ones that are not ignored, or of the latter alone with -Untracked.
    .DESCRIPTION
    A tracked file that is deleted in the working tree is listed too.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [switch]$Untracked
    )

    $selection = if ($Untracked) { @('--others') } else { @('--cached', '--others') }
    $listed = Invoke-ConventionGit -Root $Root -ArgumentList (@('ls-files', '-z', '--exclude-standard') + $selection)
    if ($listed.ExitCode -ne 0)
    {
        Stop-ConventionRun -Message "git ls-files failed: $($listed.Error.Trim())"
    }

    return [string[]]$listed.Output.Split([char]0, [System.StringSplitOptions]::RemoveEmptyEntries)
}

function Get-RepositoryPath
{
    <#
    .SYNOPSIS
    The files that git tracks or would add (untracked and not ignored) and the folders above them, repository-relative with /.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $set = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($entry in Get-ConventionFile -Root $Root)
    {
        $null = $set.Add($entry)
        for ($slash = $entry.LastIndexOf('/', [System.StringComparison]::Ordinal)
            $slash -gt 0
            $slash = $entry.LastIndexOf('/', $slash - 1, [System.StringComparison]::Ordinal))
        {
            $null = $set.Add($entry.Substring(0, $slash))
        }
    }

    return [string[]]$set
}

Export-ModuleMember -Function Stop-ConventionRun, Invoke-ConventionGit, Read-ConventionLine, Get-ConventionFile,
Get-RepositoryPath
