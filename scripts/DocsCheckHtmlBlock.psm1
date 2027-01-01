# The raw HTML blocks of Markdown, fed the lines of a document in order, for the classification of lines of the sentences rule.
# A block runs to the next blank line, pre, script, style, textarea and a comment to their end, and every block to the end of the
# block quote that holds it and of the list item that opens on its first line (https://github.github.com/gfm/#html-blocks).
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The prefixes of a block quote and of a list item, which a heading or a fence can follow
$script:Container = [regex]::new('^ {0,3}(?:>[ \t]?|(?:[-*+]|[0-9]{1,9}[.)])[ \t]+)', 'CultureInvariant')
$script:Quote = [regex]::new('^(?: {0,3}>[ \t]?)+', 'CultureInvariant')
# The tag names that open a block which may interrupt a paragraph
$script:BlockTag = [System.Collections.Generic.HashSet[string]]::new(
    [string[]](('address article aside base basefont blockquote body caption center col colgroup dd details ' +
            'dialog dir div dl dt fieldset figcaption figure footer form frame frameset h1 h2 h3 h4 h5 h6 ' +
            'head header hr html iframe legend li link main menu menuitem nav noframes ol optgroup option p ' +
            'param search section summary table tbody td tfoot th thead title tr track ul') -split ' '),
    [System.StringComparer]::Ordinal)
# A complete opening or closing tag alone on its line, which opens a block that cannot interrupt a paragraph
$script:CompleteTag = [regex]::new(
    '^ {0,3}(?:<[A-Za-z][A-Za-z0-9-]*(?:\s+[A-Za-z_:][A-Za-z0-9_.:-]*(?:\s*=\s*(?:[^\s"''=<>`]+|''[^'']*''|"[^"]*"))?)*\s*/?>|</[A-Za-z][A-Za-z0-9-]*\s*>)[ \t]*\z',
    'CultureInvariant')
$script:ListPrefix = [regex]::new('^\s*(?:[-*+]|[0-9]{1,9}[.)])[ \t]+', 'CultureInvariant')
$script:Verbatim = [regex]::new('^ {0,3}<(pre|script|style|textarea)\b', 'CultureInvariant, IgnoreCase')
$script:CommentStart = [regex]::new('^ {0,3}<!--', 'CultureInvariant')
$script:TagName = [regex]::new('^ {0,3}</?([A-Za-z][A-Za-z0-9-]*)(?:[\s>]|/>|\z)', 'CultureInvariant')
# Only a bullet or the number 1 can interrupt a paragraph
$script:InterruptingItem = [regex]::new('^\s*(?:[-*+]|1[.)])[ \t]+\S', 'CultureInvariant')
# A line that leaves no paragraph open: a heading, a setext underline or a thematic break
$script:NoParagraph = [regex]::new('^ {0,3}(?:#{1,6}(?:[ \t]|\z)|=+[ \t]*\z|-+[ \t]*\z|([-*_])[ \t]*(?:\1[ \t]*){2,}\z)', 'CultureInvariant')

function Remove-DocsCheckContainer
{
    <#
    .SYNOPSIS
    The line without the prefixes of block quotes and list items.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    while ($script:Container.IsMatch($Line))
    {
        $Line = $script:Container.Replace($Line, '')
    }

    return $Line
}

function Get-DocsCheckColumn
{
    <#
    .SYNOPSIS
    The width of a prefix in columns, with a tab advancing to the next stop of four.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Prefix
    )

    $width = 0
    foreach ($character in $Prefix.ToCharArray())
    {
        $width = if ($character -eq "`t") { $width + 4 - ($width % 4) } else { $width + 1 }
    }

    return $width
}

function Measure-DocsCheckQuoteDepth
{
    <#
    .SYNOPSIS
    The number of quotation markers in front of a line.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    $match = $script:Quote.Match($Line)
    if (-not $match.Success)
    {
        return 0
    }

    return $match.Value.Split('>').Length - 1
}

function New-DocsCheckHtmlBlock
{
    <#
    .SYNOPSIS
    A scanner of raw HTML blocks, outside a block.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Close, Depth, the number of quotation markers, Column, where the text of the list item starts, and ItemOutside, whether the opening line starts with a list marker.
    Close is $null outside a block, 'blank' for a block that a blank line ends, or the expression of its end.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param()

    return [pscustomobject]@{ Close = $null; Depth = 0; Column = 0; ItemOutside = $false }
}

function Test-DocsCheckHtmlBlock
{
    <#
    .SYNOPSIS
    Whether the line belongs to the open block, which it ends when it leaves the block quote or the list item of the block.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Block,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    if ($null -eq $Block.Close)
    {
        return $false
    }

    $measured = if ($Block.ItemOutside) { $Line } else { $script:Quote.Replace($Line, '') }
    $content = $measured.TrimStart()
    $leftItem = $Block.Column -gt 0 -and $content -ne '' -and
    (Get-DocsCheckColumn -Prefix $measured.Substring(0, $measured.Length - $content.Length)) -lt $Block.Column
    if ((Measure-DocsCheckQuoteDepth -Line $Line) -lt $Block.Depth -or $leftItem)
    {
        $Block.Close = $null
    }

    return $null -ne $Block.Close
}

function Step-DocsCheckHtmlBlock
{
    <#
    .SYNOPSIS
    Takes a line of the open block, which ends the block when it holds its end.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Block,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    $inner = Remove-DocsCheckContainer -Line $Line
    $ends = if ($Block.Close -is [regex]) { $Block.Close.IsMatch($inner) } else { $inner.Trim() -eq '' }
    if ($ends)
    {
        $Block.Close = $null
    }
}

function Reset-DocsCheckHtmlBlock
{
    <#
    .SYNOPSIS
    Ends a block that a blank line would end, for a line that is no text.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Block
    )

    if ($Block.Close -is [string])
    {
        $Block.Close = $null
    }
}

function Open-DocsCheckHtmlBlock
{
    <#
    .SYNOPSIS
    Whether the line opens a block, and then the scanner is inside it unless the line also ends it.
    .DESCRIPTION
    Line is no indented code and no text that continues a paragraph with more indentation than a block may have, unless a quote prefix stands before the indentation.
    Previous is the line before when it is text and no part of an HTML block, and $null otherwise, because only then can it leave a paragraph open.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Block,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line,

        [AllowNull()]
        [object]$Previous
    )

    $inner = Remove-DocsCheckContainer -Line $Line.TrimStart()
    if ($inner -cnotmatch '^ {0,3}<')
    {
        return $false
    }

    $depth = Measure-DocsCheckQuoteDepth -Line $Line
    $Block.Depth = $depth
    $Block.ItemOutside = $script:ListPrefix.IsMatch($Line)
    $measured = if ($Block.ItemOutside) { $Line } else { $script:Quote.Replace($Line, '') }
    $Block.Column = Get-DocsCheckColumn -Prefix $script:ListPrefix.Match($measured).Value

    $verbatim = $script:Verbatim.Match($inner)
    if ($verbatim.Success -or $script:CommentStart.IsMatch($inner))
    {
        $end = if ($verbatim.Success) { [regex]::new("</$($verbatim.Groups[1].Value)>", 'CultureInvariant, IgnoreCase') }
        else { [regex]::new('-->', 'CultureInvariant') }
        if (-not $end.IsMatch($inner))
        {
            $Block.Close = $end
        }
        return $true
    }

    $name = $script:TagName.Match($inner)
    $afterParagraph = $false
    if ($null -ne $Previous -and -not $script:InterruptingItem.IsMatch($script:Quote.Replace($Line, '')) -and
        (Measure-DocsCheckQuoteDepth -Line $Previous) -ge $depth)
    {
        $before = Remove-DocsCheckContainer -Line $Previous
        # The stars of a spaced rule look like list markers, so the line counts with them too
        $afterParagraph = $before.Trim() -ne '' -and -not $script:NoParagraph.IsMatch($before) -and
        -not $script:NoParagraph.IsMatch($script:Quote.Replace($Previous, ''))
    }
    if (($name.Success -and $script:BlockTag.Contains($name.Groups[1].Value.ToLowerInvariant())) -or
        (-not $afterParagraph -and $script:CompleteTag.IsMatch($inner)))
    {
        $Block.Close = 'blank'
        return $true
    }

    return $false
}

Export-ModuleMember -Function Get-DocsCheckColumn, Remove-DocsCheckContainer, New-DocsCheckHtmlBlock,
Test-DocsCheckHtmlBlock, Step-DocsCheckHtmlBlock, Reset-DocsCheckHtmlBlock, Open-DocsCheckHtmlBlock
