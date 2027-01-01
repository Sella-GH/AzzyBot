# The comment that silences one rule on one line, in the form that every check of the lines takes.
# docs/500-operations/010-text-checks.md#the-conventions-check describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-ConventionWaiver
{
    <#
    .SYNOPSIS
    The waiver comments of a file.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Rule and HasReason, whether a reason follows the rule.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $waiver = [System.Collections.Generic.List[object]]::new()
    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        $match = [regex]::Match($Lines[$n], 'conventions-check:\s*allow\s+(?<rule>[a-z][a-z-]*)(?<rest>.*)$', 'IgnoreCase')
        if (-not $match.Success)
        {
            continue
        }

        # What follows the end of the comment is no reason
        $rest = ($match.Groups['rest'].Value -replace '(?:-->|\*/|#>).*$', '').Trim()
        $waiver.Add([pscustomobject]@{
                Line = $n + 1
                Rule = $match.Groups['rule'].Value.ToLowerInvariant()
                HasReason = $rest -match '^-\s+\S'
            })
    }

    return $waiver.ToArray()
}

function Test-ConventionWaived
{
    <#
    .SYNOPSIS
    Whether a waiver with a reason silences the rule on a line: it stands on that line or the one above, or on those of AlsoLine.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Waiver,

        [Parameter(Mandatory)]
        [string]$Rule,

        [Parameter(Mandatory)]
        [int]$LineNumber,

        [int]$AlsoLine = 0
    )

    foreach ($entry in $Waiver)
    {
        $near = $entry.Line -in $LineNumber, ($LineNumber - 1)
        if (-not $near -and $AlsoLine -gt 0)
        {
            $near = $entry.Line -in $AlsoLine, ($AlsoLine - 1)
        }
        if ($near -and $entry.Rule -eq $Rule -and $entry.HasReason)
        {
            return $true
        }
    }

    return $false
}

Export-ModuleMember -Function Get-ConventionWaiver, Test-ConventionWaived
