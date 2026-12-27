# The look at the folder from which the local check is started: the script checks the repository that it lies in, which can be another one.
# docs/500-operations/030-local-check.md describes the local check.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')

function Get-LocalCheckOtherRepository
{
    <#
    .SYNOPSIS
    The root of the repository that a folder belongs to when it is another one than that of Root, or an empty text.
    .DESCRIPTION
    A folder that belongs to no repository and another worktree of the same clone give an empty text.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [string]$Location = (Get-Location -PSProvider FileSystem).ProviderPath
    )

    $question = @('rev-parse', '--path-format=absolute', '--git-common-dir')
    $here = @(Invoke-Git -Path $Location -ArgumentList $question -OnFailure Null) | Select-Object -First 1
    $own = @(Invoke-Git -Path $Root -ArgumentList $question -OnFailure Null) | Select-Object -First 1
    if (-not $here -or $here -eq $own)
    {
        return ''
    }
    $top = @(Invoke-Git -Path $Location -ArgumentList @('rev-parse', '--show-toplevel') -OnFailure Null) |
        Select-Object -First 1

    return "$($top ? $top : $here)"
}

Export-ModuleMember -Function Get-LocalCheckOtherRepository
