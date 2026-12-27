# The repository on GitHub behind the remote origin, read from its address and without a call of gh.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')

function ConvertFrom-GitHubRemoteUrl
{
    <#
    .SYNOPSIS
    The owner/name of the address of a remote on github.com (https, ssh:// or git@github.com:owner/name.git), or an empty text for any other address.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Url
    )

    $match = [regex]::Match($Url.Trim(), '^(?:https?://(?:[^@/]+@)?github\.com/|ssh://(?:[^@/]+@)?github\.com(?::[0-9]+)?/|[^@/\s]+@github\.com:)(?<owner>[A-Za-z0-9._-]+)/(?<name>[A-Za-z0-9._-]+?)(?:\.git)?/?\z')

    return $match.Success ? "$($match.Groups['owner'].Value)/$($match.Groups['name'].Value)" : ''
}

function Get-OriginRepository
{
    <#
    .SYNOPSIS
    The owner/name of the repository behind the remote origin, or an empty text without one on GitHub.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $addresses = @(Invoke-Git -Path $Root -ArgumentList @('remote', 'get-url', 'origin') -OnFailure Null)

    return ConvertFrom-GitHubRemoteUrl -Url "$($addresses | Select-Object -First 1)"
}

Export-ModuleMember -Function ConvertFrom-GitHubRemoteUrl, Get-OriginRepository
