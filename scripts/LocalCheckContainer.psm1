# Runs a command in a Linux container on a clone of the checked commit, for the steps of the local check that test on Linux.
# docs/500-operations/080-script-tests-on-linux.md describes the container.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckDocker.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTools.psm1')
Import-Module (Join-Path $PSScriptRoot 'ProcessRunner.psm1')

# What bash runs first in the container, with the commit as its first argument. /source is the Git directory, which is read-only.
# The clone has its own files, with the line endings of Linux, and a branch at the commit, which also works for a commit that no branch has.
$script:CloneCommand = @(
    'git config --global --add safe.directory ''*'''
    'git clone -q --shared --no-checkout /source /work'
    'cd /work'
    'git checkout -q -B script-test "$1"'
)

function Test-LinuxHost
{
    <#
    .SYNOPSIS
    Whether this run is on Linux.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param()

    return $IsLinux
}

function Install-ContainerImage
{
    <#
    .SYNOPSIS
    Pulls an image when it is missing, and returns the exit code of the pull or 0.
    .DESCRIPTION
    Without a network it throws a WebException, which skips the step.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$DockerPath,

        [Parameter(Mandatory)]
        [string]$ImageName,

        [Parameter(Mandatory)]
        [string]$Log
    )

    if ((Invoke-Process -FilePath $DockerPath -ArgumentList @('image', 'inspect', $ImageName)).ExitCode -eq 0)
    {
        return 0
    }

    $code = Invoke-Logged $Log $DockerPath @('pull', '--quiet', $ImageName)
    if ($code -ne 0)
    {
        $message = "$(Get-Content -LiteralPath $Log -Tail 1)"
        if (Test-DockerNetworkError -Message $message)
        {
            throw [System.Net.WebException]::new("the pull of the image failed: $message")
        }
    }

    return $code
}

function Invoke-CommitContainer
{
    <#
    .SYNOPSIS
    Clones the commit of HEAD in a container of a pinned image, runs commands of bash there and returns how they ended.
    .DESCRIPTION
    The container sees the Git directory of the repository, read-only, and nothing else of the machine. It is removed, also after a stopped run.
    CommandList is joined with &&, and its first command starts in the root of the clone.
    There $1 is the commit, $2 the number of processors, and ArgumentList starts at $3.
    Volume holds the target folder of each volume by its name, for downloads that stay between the runs.
    Without docker or an answer of its daemon it throws a NotSupportedException, and without a network for the image a WebException.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with ExitCode, Pulled, which is false when the image could not be pulled and ExitCode is the one of the pull, and ImageVersion.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Log,

        [Parameter(Mandatory)]
        [string]$ImagePin,

        [Parameter(Mandatory)]
        [string]$ContainerName,

        [Parameter(Mandatory)]
        [string[]]$CommandList,

        [AllowEmptyCollection()]
        [string[]]$ArgumentList = @(),

        [System.Collections.IDictionary]$Volume = @{}
    )

    $local = Get-LocalDocker
    $docker = $local.FilePath
    # Docker refuses more processors than it has
    $processors = [System.Math]::Min(8, $local.ProcessorCount)

    $pin = Get-ToolPin -Name $ImagePin
    $code = Install-ContainerImage -DockerPath $docker -ImageName $pin.image -Log $Log
    if ($code -ne 0)
    {
        return [pscustomobject]@{ ExitCode = $code; Pulled = $false; ImageVersion = $pin.version }
    }

    $commit = @(Invoke-Git -Path $Root -ArgumentList @('rev-parse', '--verify', 'HEAD'))[0]
    $gitDirectory = @(
        Invoke-Git -Path $Root -ArgumentList @('rev-parse', '--path-format=absolute', '--git-common-dir'))[0]
    $source = "source=$gitDirectory"
    # docker reads the value of --mount as a line of CSV, so a comma in the path would end the field
    if ($source -match '[",]')
    {
        $source = "`"$($source.Replace('"', '""'))`""
    }
    $mounts = @('--mount', "type=bind,$source,target=/source,readonly") + @(
        foreach ($entry in $Volume.GetEnumerator() | Sort-Object -Property Key -Culture 'en-US')
        {
            '--mount', "type=volume,source=$($entry.Key),target=$($entry.Value)"
        })
    $name = "$ContainerName-$([guid]::NewGuid().ToString('N'))"
    $arguments = @('run', '--rm', '--init', '--name', $name, '--cpus', "$processors") + $mounts +
    @($pin.image, 'bash', '-c', (@($script:CloneCommand + $CommandList) -join ' && '), 'bash', $commit, "$processors") +
    $ArgumentList
    try
    {
        $code = Invoke-Logged $Log $docker $arguments
    }
    finally
    {
        # A stopped run would otherwise leave the container behind
        $null = Invoke-Process -FilePath $docker -ArgumentList @('rm', '--force', $name)
    }

    return [pscustomobject]@{ ExitCode = $code; Pulled = $true; ImageVersion = $pin.version }
}

Export-ModuleMember -Function Test-LinuxHost, Invoke-CommitContainer
