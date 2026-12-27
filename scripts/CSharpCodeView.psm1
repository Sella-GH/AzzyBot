# The C# lexer of the rules that read comments and strings: the code with comments and strings blanked out, and the offsets of a text mapped to lines.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A C# string literal: raw (with three or more quotes), verbatim or regular, each also interpolated. A hole of a regular one may hold regular strings
$script:StringToken = '\$*(?<quotes>"{3,})[\s\S]*?\k<quotes>|(?:\$@|@\$?)"(?:[^"]|"")*"|\$"(?:[^"\\\r\n{]|\\.|\{\{|\{(?:[^{}"\r\n]|"(?:[^"\\\r\n]|\\.)*")*\})*"|\$?"(?:[^"\\\r\n]|\\.)*"'
# The tokens that hide code: a string literal, a char literal and a comment, found leftmost first as the compiler reads them
$script:Lexeme = [regex]::new('(?<string>' + $script:StringToken + ')|''(?:[^''\\\r\n]|\\.)+''|//[^\n]*|/\*[\s\S]*?(?:\*/|$)')

function Get-LineStart
{
    <#
    .SYNOPSIS
    The offset of every line of a text that is the lines joined by a line feed, for the mapping of an offset to a line number.
    #>
    [OutputType([int[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $start = [int[]]::new($Lines.Count)
    $offset = 0
    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        $start[$n] = $offset
        $offset += $Lines[$n].Length + 1
    }

    return $start
}

function Get-LineNumber
{
    <#
    .SYNOPSIS
    The 1-based number of the line that holds an offset.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [int[]]$LineStart,

        [Parameter(Mandatory)]
        [int]$Offset
    )

    $index = [System.Array]::BinarySearch($LineStart, $Offset)
    if ($index -lt 0)
    {
        $index = (-bnot $index) - 1
    }

    return $index + 1
}

function Get-SemicolonOffset
{
    <#
    .SYNOPSIS
    The offsets of the semicolons in the text of a string literal, where the code of an interpolation hole does not count.
    #>
    [OutputType([int[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Token
    )

    $text = $Token
    $dollar = [regex]::Match($Token, '^@?(\$*)').Groups[1].Length
    if ($dollar -gt 0)
    {
        # A hole is blanked out with the same length, so that the offsets stay right. With several $ a hole takes as many braces, and fewer are text
        $hole = if ($dollar -gt 1) { "\{{$dollar}(?!\{)[^{}]*\}{$dollar}" } else { '(?<!\{)\{(?!\{)[^{}]*\}' }
        $text = [regex]::Replace($Token, $hole, { param($m) ' ' * $m.Length })
    }

    $found = [System.Collections.Generic.List[int]]::new()
    for ($i = $text.IndexOf(';', [System.StringComparison]::Ordinal)
        $i -ge 0
        $i = $text.IndexOf(';', $i + 1, [System.StringComparison]::Ordinal))
    {
        $found.Add($i)
    }

    return $found.ToArray()
}

function Get-CodeView
{
    <#
    .SYNOPSIS
    The views of a C# text that the rules read.
    .DESCRIPTION
    The blanks keep the length and the line feeds, so that an offset in the view is the same offset in the text.
    A string keeps its quotes, so that a pattern that ends in front of a literal still matches.
    .OUTPUTS
    System.Collections.Hashtable with Text, the text with every comment and the inside of every string blanked out, Comment, the comments alone, and Strings, the string literals by offset.
    #>
    [OutputType([hashtable])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $view = $Text.ToCharArray()
    $comment = $Text.ToCharArray()
    for ($i = 0; $i -lt $comment.Length; $i++)
    {
        if ($comment[$i] -ne "`n")
        {
            $comment[$i] = ' '
        }
    }
    $strings = [System.Collections.Generic.SortedList[int, string]]::new()
    foreach ($lexeme in $script:Lexeme.Matches($Text))
    {
        $from = $lexeme.Index
        $to = $lexeme.Index + $lexeme.Length
        if ($lexeme.Groups['string'].Success)
        {
            $strings.Add($lexeme.Index, $lexeme.Value)
            $from = $Text.IndexOf('"', $lexeme.Index, [System.StringComparison]::Ordinal) + 1
            $to--
        }
        if (-not $lexeme.Groups['string'].Success -and $lexeme.Value[0] -eq '/')
        {
            for ($i = $from; $i -lt $to; $i++)
            {
                $comment[$i] = $Text[$i]
            }
        }
        for ($i = $from; $i -lt $to; $i++)
        {
            if ($view[$i] -ne "`n")
            {
                $view[$i] = ' '
            }
        }
    }

    return @{ Text = [string]::new($view); Comment = [string]::new($comment); Strings = $strings }
}

Export-ModuleMember -Function Get-CodeView, Get-LineStart, Get-LineNumber, Get-SemicolonOffset
