# The one way the scripts read an MSBuild property: dotnet msbuild -getProperty through Invoke-Process.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ProcessRunner.psm1')

function Get-MSBuildProperty
{
    <#
    .SYNOPSIS
    The value of a property that MSBuild evaluates for a project, trimmed.
    .DESCRIPTION
    Project is relative to the current location or absolute.
    Configuration, when given, is the Configuration property of the evaluation.
    A nonzero exit code of dotnet throws with its output lines.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Project,

        [Parameter(Mandatory)]
        [string]$Name,

        [string]$Configuration
    )

    $arguments = @(
        'msbuild', $Project, "-getProperty:$Name"
        if ($Configuration)
        {
            "-p:Configuration=$Configuration"
        }
    )
    $result = Invoke-Process -FilePath 'dotnet' -ArgumentList $arguments
    if ($result.ExitCode -ne 0)
    {
        throw "dotnet msbuild could not read $Name of ${Project} (exit code $($result.ExitCode)): $($result.Lines -join ' | ')"
    }

    return $result.Output.Trim()
}

Export-ModuleMember -Function Get-MSBuildProperty
