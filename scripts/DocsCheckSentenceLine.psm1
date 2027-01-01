# Which lines of a document are prose, for the sentences rule, and which of them a waiver comment covers.
# No prose: the front matter, indented code, fenced code, also behind a block quote or list marker, headings, table rows, raw HTML and a line that holds only a link.
# A table may leave out its outer pipes, so its rows are found from the delimiter row: the line above it and the lines below it up to a blank one.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckHtmlBlock.psm1')
Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')

# A hyphen or a colon before the reason is optional
$script:Waiver = [regex]::new(
    '^[ \t]*<!--\s*docs-check:\s*allow-sentences(?![A-Za-z0-9_-])\s*[:-]?\s*(.*?)\s*-->[ \t]*\z', 'CultureInvariant')
$script:Definition = Get-MarkdownDefinitionPattern
$script:LinkOnly = [regex]::new(
    "^\s*(?:[-*+]\s+|[0-9]+\.\s+)?(?:<?[a-z][a-z0-9+.-]*://\S+>?|!?\[[^\]]*\]\([^)]*\)|$script:Definition.*)\s*\z",
    'CultureInvariant, IgnoreCase')
$script:Delimiter = [regex]::new('^\s*\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)+\|?\s*\z', 'CultureInvariant')
$script:QuotePrefix = [regex]::new('^(?:[ \t]*>)+[ \t]?', 'CultureInvariant')
# A line that starts with a letter and holds no "<" is plain text of a paragraph, which most lines are
$script:Paragraph = [regex]::new('^\p{L}[^<]*\z', 'CultureInvariant')
# A heading can follow the marker of a list item. A declaration, such as <!DOCTYPE>, and a processing instruction are raw HTML too, while a line that starts with an inline tag is prose
$script:NoProse = [regex]::new('^ {0,3}(?:(?:[-*+]|[0-9]+[.)])\s+)*#{1,6}(?:\s|\z)|^\s*\||^\s*<[!?]', 'CultureInvariant')

function Get-DocsCheckTableRow
{
    <#
    .SYNOPSIS
    The indexes of the rows of every table that has a delimiter row, also without outer pipes and inside a block quote.
    .DESCRIPTION
    Kinds is what Get-DocsCheckLineKind gives, because a table inside code is no table.
    #>
    [OutputType([int[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string[]]$Kinds
    )

    $rows = [System.Collections.Generic.HashSet[int]]::new()
    for ($i = 0; $i -lt $Lines.Length; $i++)
    {
        if ($Kinds[$i] -cne 'text' -or -not $Lines[$i].Contains('-') -or
            -not $script:Delimiter.IsMatch($script:QuotePrefix.Replace($Lines[$i], '')))
        {
            continue
        }
        $null = $rows.Add($i - 1)
        for ($j = $i
            $j -lt $Lines.Length -and $Kinds[$j] -ceq 'text' -and $script:QuotePrefix.Replace($Lines[$j], '').Trim() -ne ''
            $j++)
        {
            $null = $rows.Add($j)
        }
    }

    return [int[]]$rows
}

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
    $kind = $Document.Kind
    $inTable = [System.Collections.Generic.HashSet[int]]::new([int[]]@(Get-DocsCheckTableRow -Lines $line -Kinds $kind))

    $prose = [bool[]]::new($line.Length)
    $waivers = [System.Collections.Generic.List[object]]::new()
    $unreasoned = [System.Collections.Generic.List[int]]::new()
    $block = New-DocsCheckHtmlBlock
    $pending = -1
    for ($i = 0; $i -lt $line.Length; $i++)
    {
        $waiver = $pending
        $pending = -1
        $isProse = $false
        $text = $line[$i]
        if ($waiver -lt 0 -and $kind[$i] -ceq 'text' -and $null -eq $block.Close -and -not $inTable.Contains($i) -and
            $script:Paragraph.IsMatch($text))
        {
            $prose[$i] = -not ($text.Contains('://') -and $script:LinkOnly.IsMatch($text))
            continue
        }
        # One pass, so that break can leave it as soon as the kind of the line is known
        while ($true)
        {
            if ($kind[$i] -cne 'text')
            {
                Reset-DocsCheckHtmlBlock -Block $block
                break
            }
            # The kinds of the lines tell where a block ends
            if (-not $Document.Html[$i])
            {
                $block.Close = $null
            }
            if ($inTable.Contains($i) -and $null -eq $block.Close)
            {
                break
            }
            $inner = $script:QuotePrefix.Replace($text, '')
            if ($null -ne $block.Close -and (Test-DocsCheckHtmlBlock -Block $block -Line $text))
            {
                Step-DocsCheckHtmlBlock -Block $block -Line $text
                break
            }
            # Only outside quoted code and raw HTML, where the comment is a comment and no example of one
            if ($inner.Contains('allow-sentences'))
            {
                $match = $script:Waiver.Match($inner)
                if ($match.Success)
                {
                    if ($match.Groups[1].Value -ne '')
                    {
                        $pending = $i
                    }
                    else
                    {
                        $unreasoned.Add($i)
                    }
                    break
                }
            }
            if ($Document.Html[$i] -and (Open-DocsCheckHtmlBlock -Block $block -Line $text))
            {
                break
            }
            $isProse = -not $script:NoProse.IsMatch($inner) -and -not $script:LinkOnly.IsMatch($inner)
            break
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

Export-ModuleMember -Function Get-DocsCheckTableRow, Get-DocsCheckProseLine
