# The entry point rule of the documentation check: AGENTS.md holds at most twelve hard rules, so it stays a router.
# docs/000-handbook/030-documentation.md owns the rule.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckFinding.psm1')

$script:MaximumHardRules = 12
$script:HardRulesHeading = [regex]::new('^## Hard rules\s*\z', 'CultureInvariant')
$script:AnyHeading = [regex]::new('^#{1,2} ', 'CultureInvariant')
$script:ListItem = [regex]::new('^(?:[-*+]|[0-9]+\.) ', 'CultureInvariant')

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

    $start = -1
    for ($i = 0; $i -lt $doc.Lines.Length -and $start -lt 0; $i++)
    {
        if ($doc.Kind[$i] -cne 'fence' -and $script:HardRulesHeading.IsMatch($doc.Lines[$i]))
        {
            $start = $i
        }
    }
    if ($start -lt 0)
    {
        return
    }

    $items = 0
    for ($i = $start + 1; $i -lt $doc.Lines.Length; $i++)
    {
        if ($doc.Kind[$i] -ceq 'fence')
        {
            continue
        }
        if ($script:AnyHeading.IsMatch($doc.Lines[$i]))
        {
            break
        }
        if ($script:ListItem.IsMatch($doc.Lines[$i]))
        {
            $items++
        }
    }
    if ($items -gt $script:MaximumHardRules)
    {
        New-DocsCheckFinding -Path $doc.Path -LineNumber ($start + 1) -Rule 'hard-rules' -Message "*Hard rules* has $items items, the limit is $script:MaximumHardRules"
    }
}

Export-ModuleMember -Function Get-DocsCheckEntryPointFinding
