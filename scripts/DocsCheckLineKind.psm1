# The kind of every line of a document: front matter, code or text, and which text lines belong to a raw HTML block.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckHtmlBlock.psm1')
Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')

$script:Quote = [regex]::new('^(?: {0,3}>[ \t]?)+', 'CultureInvariant')
$script:FenceOpening = [regex]::new('^ {0,3}(`{3,}|~{3,})(.*)\z', 'CultureInvariant')
$script:FenceClosing = [regex]::new('^(`{3,}|~{3,})\s*\z', 'CultureInvariant')
# A line that starts with a letter and holds no "<" is plain text of a paragraph, which most lines are
$script:Paragraph = [regex]::new('^\p{L}[^<]*\z', 'CultureInvariant')
$script:IndentedCode = [regex]::new('^(?: {4}|\t)', 'CultureInvariant')
$script:Heading = [regex]::new('^ {0,3}#{1,6}(?:[ \t]|\z)', 'CultureInvariant')
$script:ListItem = [regex]::new('^ {0,3}(?:[-*+]|[0-9]{1,9}[.)])(?:[ \t]|\z)', 'CultureInvariant')
# A list item at any depth, with its indentation, its marker and the space before its text
$script:AnyListItem = [regex]::new('^([ \t]*)([-*+]|[0-9]{1,9}[.)])([ \t]+(?=\S)|[ \t]*\z)', 'CultureInvariant')
$script:FenceBehindMarker = [regex]::new(
    '^[ \t]*(?:[-*+]|[0-9]{1,9}[.)])[ \t]+(?:>[ \t]?|(?:[-*+]|[0-9]{1,9}[.)])[ \t]+)*(?:`{3,}|~{3,})',
    'CultureInvariant')
$script:BlockStart = [regex]::new('^ {0,3}(?:#{1,6}(?:[ \t]|\z)|>|`{3,}|~{3,}|([-*_])[ \t]*(?:\1[ \t]*){2,}\z)', 'CultureInvariant')

function Get-IndentationWidth
{
    <#
    .SYNOPSIS
    The number of columns before the first character of a line that is no space.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    return Get-DocsCheckColumn -Prefix $Text.Substring(0, $Text.Length - $Text.TrimStart().Length)
}

function Get-ItemContentColumn
{
    <#
    .SYNOPSIS
    The column at which the text of the list item that holds a line starts, or 0 when no item holds it.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Lines,

        # The kinds of the lines before the line
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [AllowNull()]
        [string[]]$Kinds,

        # The index of the line that the item holds
        [Parameter(Mandatory)]
        [int]$Index,

        # The columns of the lines that are known by their index, to which the call adds its own
        [Parameter(Mandatory)]
        [hashtable]$Known
    )

    # The smallest indentation between the item and the line, because a line that is indented less ends the item
    $limit = Get-IndentationWidth -Text $Lines[$Index]
    $column = 0
    for ($i = $Index - 1; $i -ge 0 -and $limit -gt 0 -and $Kinds[$i] -cne 'fm'; $i--)
    {
        $text = $Lines[$i]
        if ($text.Trim() -eq '')
        {
            continue
        }

        $width = Get-IndentationWidth -Text $text
        if ($Kinds[$i] -ceq 'fence' -and -not $script:FenceBehindMarker.IsMatch($text))
        {
            $limit = [Math]::Min($limit, $width)
            continue
        }
        $item = $script:AnyListItem.Match($text)
        if ($item.Success)
        {
            $markerEnd = $width + $item.Groups[2].Length
            $content = Get-DocsCheckColumn -Prefix $item.Value
            # Five columns or more start indented code in the item, whose text then starts one column after the marker
            if ($content -eq $markerEnd -or $content -gt $markerEnd + 4)
            {
                $content = $markerEnd + 1
            }
            if ($content -le $limit)
            {
                $column = $content
                break
            }
            $limit = [Math]::Min($limit, $width)
            continue
        }

        # A line that continues a paragraph keeps the item, however little it is indented
        $lazy = $i -gt 0 -and $Kinds[$i - 1] -ceq 'text' -and $Lines[$i - 1].Trim() -ne '' -and
        -not $script:BlockStart.IsMatch($text)
        if (-not $lazy)
        {
            # From here on the search is the one of that line, and without its result a long item takes quadratic time
            if ($limit -ge $width -and $Known.ContainsKey($i))
            {
                $column = $Known[$i]
                break
            }
            $limit = [Math]::Min($limit, $width)
        }
    }

    $Known[$Index] = $column
    return $column
}

function Test-DocsCheckHeading
{
    <#
    .SYNOPSIS
    Whether a line is a heading, also in a list item or a block quote, and no text of a paragraph that is indented too far for one.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Lines,

        # The kinds of the lines before the line
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [AllowNull()]
        [string[]]$Kinds,

        [Parameter(Mandatory)]
        [int]$Index,

        # Whether the line is in a list
        [Parameter(Mandatory)]
        [bool]$InList,

        # The known columns of Get-ItemContentColumn
        [Parameter(Mandatory)]
        [hashtable]$Known
    )

    if (-not $script:Heading.IsMatch((Remove-DocsCheckContainer -Line $Lines[$Index].TrimStart())))
    {
        return $false
    }

    $column = if ($InList) { Get-ItemContentColumn -Lines $Lines -Kinds $Kinds -Index $Index -Known $Known } else { 0 }
    return (Get-IndentationWidth -Text $Lines[$Index]) -le $column + 3
}

function Open-DocsCheckFence
{
    <#
    .SYNOPSIS
    The code block that a line with a run of fence characters opens, or $null when the run is text.
    .DESCRIPTION
    The block has the Character and the Length of its opening run, the Indent of the text around it and the Floor, the indentation below which it ends.
    Quoted says that its lines carry a quote prefix, and InList that a list item holds it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Lines,

        # The kinds of the lines before the line
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [AllowNull()]
        [string[]]$Kinds,

        [Parameter(Mandatory)]
        [int]$Index,

        # Whether the lines before the line are in a list
        [Parameter(Mandatory)]
        [bool]$InList,

        # The known columns of Get-ItemContentColumn
        [Parameter(Mandatory)]
        [hashtable]$Known
    )

    $text = $Lines[$Index]
    $column = if ($InList) { Get-ItemContentColumn -Lines $Lines -Kinds $Kinds -Index $Index -Known $Known } else { 0 }
    if ((Get-IndentationWidth -Text $text) -ge $column + 4)
    {
        # The caller reads the indented code
        return $null
    }

    $bare = $text.TrimStart()
    $inner = Remove-DocsCheckContainer -Line $bare
    $open = $script:FenceOpening.Match($inner)
    if (-not $open.Success -or ($open.Groups[1].Value[0] -ceq '`' -and $open.Groups[2].Value.Contains('`')))
    {
        return $null
    }

    $prefix = $bare.Substring(0, $bare.Length - $inner.Length)
    $quoted = $prefix.Contains('>')
    $width = if ($quoted)
    {
        Get-DocsCheckColumn -Prefix ($prefix.Substring(
                $prefix.LastIndexOf('>', [System.StringComparison]::Ordinal) + 1) -creplace '^[ \t]', '')
    }
    elseif ($prefix -cne '')
    {
        Get-DocsCheckColumn -Prefix $text.Substring(0, $text.Length - $inner.Length)
    }
    else
    {
        $column
    }

    return [pscustomobject]@{
        Character = $open.Groups[1].Value[0]
        Length = $open.Groups[1].Length
        Quoted = $quoted
        Indent = $width
        Floor = $width
        InList = $script:ListItem.IsMatch($bare) -or $column -gt 0
    }
}

function Test-DocsCheckCommentOpen
{
    <#
    .SYNOPSIS
    Whether an HTML comment is open after the line, when it was Open before it. A comment mark inside a code span is text.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line,

        [Parameter(Mandatory)]
        [bool]$Open
    )

    $spans = Hide-MarkdownCode -Line $Line
    $from = 0
    while ($from -le $Line.Length)
    {
        $edge = if ($Open) { $Line.IndexOf('-->', $from, [System.StringComparison]::Ordinal) }
        else { $spans.IndexOf('<!--', $from, [System.StringComparison]::Ordinal) }
        if ($edge -lt 0)
        {
            break
        }
        $from = $edge + $(if ($Open) { 3 } else { 4 })
        $Open = -not $Open
    }

    return $Open
}

function Get-DocsCheckLineKind
{
    <#
    .SYNOPSIS
    The kind of every line, and whether it belongs to a raw HTML block.
    .DESCRIPTION
    A fence that opens behind a block quote or list marker is code too: it holds the lines that carry the quote prefix, or the indented and blank lines of the item.
    Such a fence ends at the latest at a line that is indented less than the text of the item.
    Indented code opens after a blank line, a heading, a fence or the front matter, at four columns more than the text of the item that holds the line.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Kind and Html, one entry for each line.
    Kind is fm, fence or text, and Html says whether a text line belongs to a raw HTML block.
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
    for ($i = 0; $i -lt $BodyStart; $i++)
    {
        $kind[$i] = 'fm'
    }

    $fence = $null
    $indentedCode = $false
    $inList = $false
    $known = @{}
    $comment = $false
    $inlineComment = $false
    $block = New-DocsCheckHtmlBlock
    for ($i = $BodyStart; $i -lt $Lines.Length; $i++)
    {
        $text = $Lines[$i]
        $kind[$i] = 'text'
        # A comment that opens inside a paragraph ends with it at the latest, so an unclosed one is text
        if ($comment -and $inlineComment -and
            ($text.Trim() -eq '' -or $script:BlockStart.IsMatch($text) -or $script:ListItem.IsMatch($text)))
        {
            $comment = $false
        }
        # Such a line outside every block changes no state but the list, so the tests below are left out
        if ($null -eq $fence -and $null -eq $block.Close -and -not $comment -and $script:Paragraph.IsMatch($text))
        {
            $indentedCode = $false
            $inList = $inList -and $i -gt $BodyStart -and $kind[$i - 1] -ceq 'text' -and $Lines[$i - 1].Trim() -ne ''
            continue
        }
        # A raw HTML block holds HTML up to its end, even a line that looks like code
        if ($null -ne $block.Close -and (Test-DocsCheckHtmlBlock -Block $block -Line $text))
        {
            Step-DocsCheckHtmlBlock -Block $block -Line $text
            if ($comment -or $text.Contains('<!--'))
            {
                $comment = Test-DocsCheckCommentOpen -Line $text -Open $comment
            }
            $isHtml[$i] = $true
            continue
        }
        if ($comment)
        {
            $comment = Test-DocsCheckCommentOpen -Line $text -Open $true
            continue
        }
        if ($null -ne $fence)
        {
            $bare = $text.TrimStart()
            $inside = if ($fence.Quoted) { $script:Quote.IsMatch($bare) }
            else { $bare -eq '' -or (Get-IndentationWidth -Text $text) -ge $fence.Floor }
            if ($inside)
            {
                # The quote prefix goes first, then the indentation of the item, up to its content column and three more spaces
                $rest = if ($fence.Quoted) { $script:Quote.Replace($bare, '') } else { $text }
                $closing = $script:FenceClosing.Match($rest.TrimStart())
                if ($closing.Success -and (Get-IndentationWidth -Text $rest) -le $fence.Indent + 3 -and
                    $closing.Groups[1].Value[0] -ceq $fence.Character -and $closing.Groups[1].Length -ge $fence.Length)
                {
                    $fence = $null
                }
                $kind[$i] = 'fence'
                continue
            }
            $fence = $null
        }
        # Only a line with such a run can open a fence
        if ($text.Contains('```') -or $text.Contains('~~~'))
        {
            $fence = Open-DocsCheckFence -Lines $Lines -Kinds $kind -Index $i -InList $inList -Known $known
            if ($null -ne $fence)
            {
                $inList = $fence.InList
                $indentedCode = $false
                $kind[$i] = 'fence'
                continue
            }
        }
        $indented = $script:IndentedCode.IsMatch($text)
        $blank = $text.Trim() -eq ''
        if ($indentedCode -and ($indented -or $blank))
        {
            if (-not $blank)
            {
                $kind[$i] = 'fence'
            }
            continue
        }
        $indentedCode = $false
        $before = $i - 1
        if ($indented -and -not $blank -and
            ($before -lt 0 -or $kind[$before] -cne 'text' -or $Lines[$before].Trim() -eq '' -or
            (Test-DocsCheckHeading -Lines $Lines -Kinds $kind -Index $before -InList $inList -Known $known)))
        {
            $column = if ($inList) { Get-ItemContentColumn -Lines $Lines -Kinds $kind -Index $i -Known $known } else { 0 }
            $inList = $column -gt 0
            if ((Get-IndentationWidth -Text $text) -ge $column + 4)
            {
                $kind[$i] = 'fence'
                $indentedCode = -not $inList
                if ($inList)
                {
                    # Indented code has no closing run, so no character closes it
                    $fence = [pscustomobject]@{
                        Character = [char]0
                        Length = 0
                        Quoted = $false
                        Indent = $column
                        Floor = $column + 4
                        InList = $true
                    }
                }
                continue
            }
        }
        if (-not $blank -and -not $indented)
        {
            # A line without a marker after a text line continues the paragraph lazily and keeps the item, unless it starts a block
            $lazy = $before -ge 0 -and $kind[$before] -ceq 'text' -and $Lines[$before].Trim() -ne '' -and
            -not $script:BlockStart.IsMatch($text)
            $inList = $script:ListItem.IsMatch($text) -or
            ($inList -and ($lazy -or
                (Get-ItemContentColumn -Lines $Lines -Kinds $kind -Index $i -Known $known) -gt 0))
        }
        if ($text.Contains('<!--'))
        {
            $comment = Test-DocsCheckCommentOpen -Line $text -Open $false
            $inlineComment = (Remove-DocsCheckContainer -Line $text).TrimStart() -cnotmatch '^<!--'
        }
        if ($text.Contains('<'))
        {
            $previous = if ($before -ge 0 -and $kind[$before] -ceq 'text' -and -not $isHtml[$before]) { $Lines[$before] }
            else { $null }
            $isHtml[$i] = Open-DocsCheckHtmlBlock -Block $block -Line $text -Previous $previous
        }
    }

    return [pscustomobject]@{ Kind = $kind; Html = $isHtml }
}

Export-ModuleMember -Function Get-DocsCheckLineKind
