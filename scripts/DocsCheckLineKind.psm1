# What every line of a document is, as Markdig reads it: front matter, code, raw HTML, a table, a heading or other text.
# PowerShell ships Markdig for ConvertFrom-Markdown, which itself returns only HTML and no lines.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$builder = [Markdig.MarkdownPipelineBuilder, Markdig.Signed]::new()
$null = [Markdig.MarkdownExtensions, Markdig.Signed]::UsePipeTables($builder)
$script:Pipeline = $builder.Build()

$script:HeadingText = [regex]::new('^#{1,6}(?:[ \t]+|\z)(.*?)(?:(?:^|[ \t]+)#+)?[ \t]*\z', 'CultureInvariant, Singleline')
# The line below an underlined heading, and what a quote puts in front of its further lines
$script:Underline = [regex]::new('\n[^\n]*\z', 'CultureInvariant')
$script:LineStart = [regex]::new('\s*\n(?:[ \t]*>)*\s*', 'CultureInvariant')

function Get-LineIndex
{
    <#
    .SYNOPSIS
    The index of the line that holds a position of the text.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        # The position at which each line starts
        [Parameter(Mandatory)]
        [int[]]$Starts,

        [Parameter(Mandatory)]
        [int]$Position
    )

    $index = [System.Array]::BinarySearch($Starts, $Position)

    # Between two starts the search returns the complement of the next one
    return $index -ge 0 ? $index : (-bnot $index) - 1
}

function Get-DocsCheckLineKind
{
    <#
    .SYNOPSIS
    The kind of every line, and the headings.
    .DESCRIPTION
    A heading, a table and a block count inside a quote and a list item too.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Kind, Html, HtmlStart and Table, one entry for each line, and Headings.
    Kind is fm, fence, also for indented code, or text.
    Html says whether a text line belongs to a block of raw HTML, HtmlStart whether it is the first one of the block, and Table whether it belongs to a table.
    Headings have Line, counted from 1, LineCount, Level and Text.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Lines,

        # The number of front matter lines
        [int]$BodyStart = 0
    )

    $kind = [string[]]::new($Lines.Length)
    $isHtml = [bool[]]::new($Lines.Length)
    $isHtmlStart = [bool[]]::new($Lines.Length)
    $isTable = [bool[]]::new($Lines.Length)
    $headings = [System.Collections.Generic.List[object]]::new()
    $starts = [int[]]::new($Lines.Length)
    $body = [System.Text.StringBuilder]::new()
    for ($i = 0; $i -lt $Lines.Length; $i++)
    {
        $kind[$i] = $i -lt $BodyStart ? 'fm' : 'text'
        $starts[$i] = $body.Length
        # The front matter is no Markdown, and its empty lines keep the numbers of the others
        $null = $body.Append($i -lt $BodyStart ? '' : $Lines[$i]).Append("`n")
    }

    $text = $body.ToString()
    $document = [Markdig.Markdown, Markdig.Signed]::Parse($text, $script:Pipeline)
    foreach ($block in [Markdig.Syntax.MarkdownObjectExtensions, Markdig.Signed]::Descendants($document))
    {
        $isCode = $block -is [Markdig.Syntax.CodeBlock, Markdig.Signed]
        if (-not $isCode -and $block -isnot [Markdig.Syntax.HtmlBlock, Markdig.Signed] -and
            $block -isnot [Markdig.Syntax.HeadingBlock, Markdig.Signed] -and
            $block -isnot [Markdig.Extensions.Tables.Table, Markdig.Signed])
        {
            continue
        }

        $first = Get-LineIndex -Starts $starts -Position $block.Span.Start
        $last = Get-LineIndex -Starts $starts -Position ([Math]::Max($block.Span.Start, $block.Span.End))
        if ($isCode)
        {
            # The span of a fence that no line closes ends with its first line
            if ($block.Lines.Count -gt 0)
            {
                $end = Get-LineIndex -Starts $starts -Position $block.Lines.Lines[$block.Lines.Count - 1].Position
                $last = [Math]::Max($last, $end)
            }
            [System.Array]::Fill($kind, 'fence', $first, $last - $first + 1)
        }
        elseif ($block -is [Markdig.Syntax.HtmlBlock, Markdig.Signed])
        {
            [System.Array]::Fill($isHtml, $true, $first, $last - $first + 1)
            $isHtmlStart[$first] = $true
        }
        elseif ($block -is [Markdig.Syntax.HeadingBlock, Markdig.Signed])
        {
            $source = $text.Substring($block.Span.Start, $block.Span.Length)
            $headings.Add([pscustomobject]@{
                    Line = $first + 1
                    LineCount = $last - $first + 1
                    Level = $block.Level
                    Text = $block.IsSetext ?
                    $script:LineStart.Replace($script:Underline.Replace($source, ''), ' ').Trim() :
                    $script:HeadingText.Match($source).Groups[1].Value
                })
        }
        else
        {
            [System.Array]::Fill($isTable, $true, $first, $last - $first + 1)
        }
    }

    return [pscustomobject]@{
        Kind = $kind
        Html = $isHtml
        HtmlStart = $isHtmlStart
        Table = $isTable
        Headings = $headings.ToArray()
    }
}

Export-ModuleMember -Function Get-DocsCheckLineKind
