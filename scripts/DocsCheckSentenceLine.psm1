# Which lines of a document are prose, for the sentences rule, and which of them a waiver comment covers.
# No prose: the front matter, indented code, fenced code, also behind a block quote or list marker, headings, table rows, raw HTML and a line that holds only a link.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')

# A hyphen or a colon before the reason is optional
$script:Waiver = [regex]::new(
    '^[ \t]*<!--\s*docs-check:\s*allow-sentences(?![A-Za-z0-9_-])\s*[:-]?\s*(.*?)\s*-->[ \t]*\z', 'CultureInvariant')
$script:Definition = Get-MarkdownDefinitionPattern
$script:LinkOnly = [regex]::new(
    "^\s*(?:[-*+]\s+|[0-9]+\.\s+)?(?:<?[a-z][a-z0-9+.-]*://\S+>?|!?\[[^\]]*\]\([^)]*\)|$script:Definition.*)\s*\z",
    'CultureInvariant, IgnoreCase')
$script:QuotePrefix = [regex]::new('^(?:[ \t]*>)+[ \t]?', 'CultureInvariant')
# A row above the one that makes a table of it
$script:TableRow = [regex]::new('^\s*\|', 'CultureInvariant')

function Get-DocsCheckProseLine
{
    <#
    .SYNOPSIS
    Which lines of a document the sentences rule reads, and its waiver comments.
    .DESCRIPTION
    A waiver covers the one line below it. Indexes count from 0.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Prose, Waivers and Unreasoned.
    Prose is one flag per line, set for prose that no waiver covers.
    Waivers is one object for each comment with a reason, with the index Comment of the comment, the index Line of the line below it, -1 when there is none, and IsProse.
    Unreasoned holds the indexes of the comments without a reason.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $line = [string[]]$Document.Lines
    $isHeading = [bool[]]::new($line.Length)
    foreach ($heading in $Document.Headings)
    {
        [System.Array]::Fill($isHeading, $true, $heading.Line - 1, $heading.LineCount)
    }

    $prose = [bool[]]::new($line.Length)
    $waivers = [System.Collections.Generic.List[object]]::new()
    $unreasoned = [System.Collections.Generic.List[int]]::new()
    $pending = -1
    for ($i = 0; $i -lt $line.Length; $i++)
    {
        $waiver = $pending
        $pending = -1
        $isProse = $false
        if ($Document.HtmlStart[$i])
        {
            # Only a comment that opens a block is a comment, and one inside code or other raw HTML is an example of one
            $match = $script:Waiver.Match($script:QuotePrefix.Replace($line[$i], ''))
            if ($match.Success -and $match.Groups[1].Value -ne '')
            {
                $pending = $i
            }
            elseif ($match.Success)
            {
                $unreasoned.Add($i)
            }
        }
        elseif ($Document.Kind[$i] -ceq 'text' -and
            -not ($Document.Html[$i] -or $Document.Table[$i] -or $isHeading[$i]))
        {
            $inner = $script:QuotePrefix.Replace($line[$i], '')
            $isProse = -not $script:TableRow.IsMatch($inner) -and -not $script:LinkOnly.IsMatch($inner)
        }
        if ($waiver -ge 0)
        {
            $waivers.Add([pscustomobject]@{ Comment = $waiver; Line = $i; IsProse = $isProse })
        }
        $prose[$i] = $isProse -and $waiver -lt 0
    }
    if ($pending -ge 0)
    {
        $waivers.Add([pscustomobject]@{ Comment = $pending; Line = -1; IsProse = $false })
    }

    return [pscustomobject]@{ Prose = $prose; Waivers = $waivers.ToArray(); Unreasoned = $unreasoned.ToArray() }
}

Export-ModuleMember -Function Get-DocsCheckProseLine
