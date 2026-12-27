# The entries of git status, for the scripts that need to know which files a run touched.
# docs/500-operations/030-local-check.md describes the local check that uses it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')

function Get-GitStatusEntry
{
    <#
    .SYNOPSIS
    The entries of git status with every untracked file listed.
    .DESCRIPTION
    Throws when git fails.
    The path of a renamed or copied file is the new one.
    A changed submodule is an entry too, whatever the settings of git and .gitmodules say.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status, the code of git (XY, ?? for an untracked file), and Path.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [string]$WorkingDirectory = (Get-Location).ProviderPath
    )

    $result = Invoke-Git -Path $WorkingDirectory -ArgumentList @(
        'status', '--porcelain', '-z', '--untracked-files=all', '--ignore-submodules=none') -OnFailure Result
    if ($result.ExitCode -ne 0)
    {
        throw [System.InvalidOperationException]::new("git status failed (exit code $($result.ExitCode)): $($result.Error.Trim())")
    }

    $token = @($result.Output -split "`0" | Where-Object { $_ -ne '' })
    $entries = [System.Collections.Generic.List[pscustomobject]]::new()
    for ($i = 0; $i -lt $token.Count; $i++)
    {
        $status = $token[$i].Substring(0, 2)
        $entries.Add([pscustomobject]@{ Status = $status; Path = $token[$i].Substring(3) })
        if ($status.Contains('R') -or $status.Contains('C'))
        {
            $i++
        }
    }

    return $entries.ToArray()
}

Export-ModuleMember -Function Get-GitStatusEntry
