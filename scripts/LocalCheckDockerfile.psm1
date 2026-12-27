# The step of the local check that lets Docker check each Dockerfile without building it.
# docs/500-operations/030-local-check.md#the-general-steps describes the step, and docs/000-handbook/420-containers.md has the rules for a Dockerfile.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckDocker.psm1')

function Invoke-DockerfileStep
{
    <#
    .SYNOPSIS
    docker build --check for every tracked file named Dockerfile or <name>.Dockerfile, with the root of the repository as the context.
    .DESCRIPTION
    Docker ends with an exit code other than 0 for a warning too.
    It takes the version of the syntax that the file names, so the step needs no pin.
    Without a Dockerfile the step passes and does not ask for Docker.
    Without docker or an answer of its daemon it throws a NotSupportedException, and without a network for the syntax or a base image a WebException.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $listing = @('ls-files', '--', ':(glob,icase)**/Dockerfile', ':(glob,icase)**/*.Dockerfile')
    $files = @(Invoke-Git -Path $Context.Root -ArgumentList $listing -UnquotedPaths |
            Where-Object { Test-Path -LiteralPath (Join-Path $Context.Root $_) })
    if ($files.Count -eq 0)
    {
        return New-StepResult -Status PASS -Detail 'no Dockerfile'
    }
    $docker = (Get-LocalDocker).FilePath

    $wrong = [System.Collections.Generic.List[string]]::new()
    $offline = ''
    foreach ($file in $files)
    {
        $start = @(Get-Content -LiteralPath $Log -ErrorAction Ignore).Count
        if ((Invoke-Logged $Log $docker @('build', '--check', "--file=$file", '.')) -eq 0)
        {
            continue
        }
        # Only the lines that begin so are words of docker, because it also prints the lines of the file
        $problem = @(Get-Content -LiteralPath $Log | Select-Object -Skip $start | Where-Object { $_ -cmatch '^ERROR: ' })
        if (Test-DockerNetworkError -Message ($problem -join "`n"))
        {
            $offline = "docker cannot reach a registry for ${file}: $($problem[-1])"
            continue
        }
        $wrong.Add($file)
    }
    if ($wrong.Count -gt 0)
    {
        return New-StepResult -Status FAIL -Detail "findings in the log: $($wrong -join ', ')"
    }
    if ($offline)
    {
        throw [System.Net.WebException]::new($offline)
    }

    return New-StepResult -Status PASS -Detail "$($files.Count) Dockerfiles"
}

Export-ModuleMember -Function Invoke-DockerfileStep
