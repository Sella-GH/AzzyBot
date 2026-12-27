# The finding that every convention rule reports: the record that a rule builds and the runner of scripts/ConventionCheck.psm1 completes.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function New-ConventionFinding
{
    <#
    .SYNOPSIS
    A finding of one rule on one line.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, which is empty until the runner sets it, Line, Rule, Message and AlsoLine, a second line that can carry the waiver, or 0.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [int]$LineNumber,

        [Parameter(Mandatory)]
        [string]$Rule,

        [Parameter(Mandatory)]
        [string]$Message,

        [int]$AlsoLine = 0
    )

    return [pscustomobject]@{ Path = ''; Line = $LineNumber; Rule = $Rule; Message = $Message; AlsoLine = $AlsoLine }
}

Export-ModuleMember -Function New-ConventionFinding
