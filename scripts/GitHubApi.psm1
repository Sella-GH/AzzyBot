# The reads from the GitHub API that the scripts share: a GET, and the newest release among tag names.
# docs/500-operations/030-local-check.md describes the pins, whose releases it reads.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GhCommand.psm1')

function Invoke-GitHubApi
{
    <#
    .SYNOPSIS
    The parsed answer of a GET of the GitHub API, from gh when it is installed and succeeds, else from the GitHub API without a login.
    .DESCRIPTION
    A list is returned as its elements.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [string]$Uri,

        [Parameter(Mandatory)]
        [string]$WorkingDirectory
    )

    if (Find-Gh)
    {
        $result = Invoke-Gh -Path $WorkingDirectory -ArgumentList @('api', $Uri)
        if ($result.ExitCode -eq 0)
        {
            return ConvertFrom-Json -InputObject $result.Output
        }
    }

    # Invoke-RestMethod writes a list as one object, and returning the variable writes its elements
    $request = @{
        Uri = "https://api.github.com/$Uri"
        Headers = @{ Accept = 'application/vnd.github+json' }
        ConnectionTimeoutSeconds = 30
        OperationTimeoutSeconds = 30
    }
    $answer = Invoke-RestMethod @request
    return $answer
}

function Select-NewestStableTag
{
    <#
    .SYNOPSIS
    The highest release tag among tag names, compared by version, or $null when none is a release.
    .DESCRIPTION
    A release tag is three numbers separated by dots, such as 0.24.1.
    Names such as 0.25.0-rc1, latest or v1 are no release.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [string[]]$Names = @()
    )

    $releases = @($Names | Where-Object { $_ -match '^[0-9]+\.[0-9]+\.[0-9]+\z' })
    if ($releases.Count -eq 0)
    {
        return $null
    }

    return $releases | Sort-Object -Property { [version]$_ } -Descending | Select-Object -First 1
}

Export-ModuleMember -Function Invoke-GitHubApi, Select-NewestStableTag
