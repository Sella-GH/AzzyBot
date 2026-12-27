# The Docker of this machine for the steps of the local check that need it, and what it says without a network.
# docs/500-operations/030-local-check.md describes the local check.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ProcessRunner.psm1')

# What docker says about a registry that it cannot reach. An image or a digest that does not exist is no such error.
$script:NetworkError = 'failed to do request|dial |no such host|i/o timeout|deadline exceeded|TLS handshake|connection (?:refused|reset)|network is unreachable|request canceled|proxyconnect|unexpected EOF|Service Unavailable|Bad Gateway|toomanyrequests'

# A daemon that is starting or hangs keeps docker waiting without an end
$script:InfoTimeoutSeconds = 60

function Get-LocalDocker
{
    <#
    .SYNOPSIS
    The path of docker and the number of processors that its daemon gives a Linux container.
    .DESCRIPTION
    Without docker on PATH, without an answer of the daemon within a minute and with Windows containers it throws a NotSupportedException, which skips the step.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with FilePath and ProcessorCount.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param()

    $program = Get-Command docker -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $program)
    {
        throw [System.NotSupportedException]::new('docker is not on PATH')
    }
    $request = @{
        FilePath = $program.Source
        ArgumentList = @('info', '--format', '{{.OSType}} {{.NCPU}}')
        TimeoutSeconds = $script:InfoTimeoutSeconds
    }
    $info = Invoke-Process @request
    if ($info.TimedOut)
    {
        throw [System.NotSupportedException]::new("the Docker daemon does not answer within $script:InfoTimeoutSeconds seconds")
    }
    $answer = $info.Output.Trim()
    if ($info.ExitCode -eq 0 -and $answer -cmatch '^linux (?<count>[1-9][0-9]*)\z')
    {
        return [pscustomobject]@{ FilePath = $program.Source; ProcessorCount = [int]$Matches.count }
    }
    if ($info.ExitCode -eq 0 -and $answer -cmatch '^windows ')
    {
        throw [System.NotSupportedException]::new('Docker runs Windows containers, so switch it to Linux containers')
    }
    $reason = @($info.Error -split "`r?`n" | Where-Object { $_ -ne '' }) | Select-Object -First 1
    throw [System.NotSupportedException]::new("the Docker daemon does not answer: $reason")
}

function Test-DockerNetworkError
{
    <#
    .SYNOPSIS
    Whether an error message of docker says that it cannot reach a registry.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Message
    )

    return $Message -match $script:NetworkError
}

Export-ModuleMember -Function Get-LocalDocker, Test-DockerNetworkError
