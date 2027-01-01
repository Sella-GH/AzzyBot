# The entry point rule of the documentation check: AGENTS.md holds at most twelve hard rules, so it stays a router.
# docs/000-handbook/030-documentation.md owns the rule.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckFinding.psm1')

$script:MaximumHardRules = 12
# An indented item belongs to the rule above it
$script:ListItem = [regex]::new('^(?:[-*+]|[0-9]{1,9}[.)])[ \t]', 'CultureInvariant')

function Get-DocsCheckEntryPointFinding
{
    <#
    .SYNOPSIS
    The finding of AGENTS.md when its Hard rules section holds more than twelve items, which are the list items outside fences up to the next heading of level one or two.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, Line, Rule and Message.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$Documents
    )

    $doc = $Documents | Where-Object { $_.Path -ceq 'AGENTS.md' } | Select-Object -First 1
    if ($null -eq $doc)
    {
        return
    }

    $start = $doc.Headings | Where-Object { $_.Level -eq 2 -and $_.Text -ceq 'Hard rules' } | Select-Object -First 1
    if ($null -eq $start)
    {
        return
    }
    $next = $doc.Headings | Where-Object { $_.Line -gt $start.Line -and $_.Level -le 2 } | Select-Object -First 1
    $end = if ($null -eq $next) { $doc.Lines.Length } else { $next.Line - 1 }

    $items = 0
    for ($i = $start.Line; $i -lt $end; $i++)
    {
        if ($doc.Kind[$i] -cne 'fence' -and $script:ListItem.IsMatch($doc.Lines[$i]))
        {
            $items++
        }
    }
    if ($items -gt $script:MaximumHardRules)
    {
        New-DocsCheckFinding -Path $doc.Path -LineNumber $start.Line -Rule 'hard-rules' -Message "*Hard rules* has $items items, the limit is $script:MaximumHardRules"
    }
}

Export-ModuleMember -Function Get-DocsCheckEntryPointFinding
