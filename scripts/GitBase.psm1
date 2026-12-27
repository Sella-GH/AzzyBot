# The ref that a change is measured against, and whether the repository has a remote.
# docs/500-operations/030-local-check.md#the-base describes the choice.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')

function Test-GitRemote
{
    <#
    .SYNOPSIS
    Whether the repository has a remote, whatever its name.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    return @(Invoke-Git -Path $Path -ArgumentList @('remote') -OnFailure Null | Where-Object { $_ }).Count -gt 0
}

function Resolve-GitBase
{
    <#
    .SYNOPSIS
    The ref that a change is measured against for a base branch.
    .DESCRIPTION
    The ref is origin/<Base>.
    A repository without a remote has no origin/<Base>, so there it is the local branch <Base>.
    A clone with a remote and without origin/<Base> is incomplete, so there the local branch does not stand in.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Ref and Found, whether Ref names a commit.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Base
    )

    $test = {
        param([string]$Name)
        $null -ne (Invoke-Git -Path $Path -ArgumentList @(
                'rev-parse', '--verify', '--quiet', "$Name^{commit}") -OnFailure Null)
    }
    $ref = "origin/$Base"
    $found = & $test $ref
    if (-not $found -and -not (Test-GitRemote -Path $Path))
    {
        $ref = $Base
        $found = & $test "refs/heads/$Base"
    }

    return [pscustomobject]@{ Ref = $ref; Found = $found }
}

Export-ModuleMember -Function Test-GitRemote, Resolve-GitBase
