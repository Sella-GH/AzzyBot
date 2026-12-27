# The texts in the JavaScript of a website for the rule sentence-case: the strings of an expression and of the members of a script.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'JavaScriptLexeme.psm1')
Import-Module (Join-Path $PSScriptRoot 'SiteText.psm1')

# The attributes and the properties of a component that show a text
$script:ShownName = 'label|title|subtitle|header|placeholder|alt|legend|description|text|message|summary|detail|hint|help'
$script:ShownName += '|(?-i:[a-z]\w*(?:Label|Title|Text|Message))'
# An attribute can write the quotation marks of a string as entities
$script:Lexeme = "$(Get-JavaScriptLexemePattern)|" +
'(?<entity>&(?<sign>quot|apos|#34|#39);(?:(?!&\k<sign>;)[^\\\n]|\\[\s\S])*&\k<sign>;)'
$script:Piece = [regex]::new($script:Lexeme)
# What stands around a string that is the whole text: nothing, or the other branch of a condition
$script:WholeStart = [regex]::new('(?:^|[?:])\s*\z')
$script:WholeEnd = [regex]::new('^\s*(?::|\z)')
# The pieces of a string: a value, an escape, and the text between them
$script:LiteralPiece = [regex]::new(
    "(?<value>$(Get-JavaScriptHolePattern))|" + '[^\\$]+|\$|' +
    '\\(?:u\{(?<code>[0-9A-Fa-f]{1,6})\}|u(?<code>[0-9A-Fa-f]{4})|x(?<code>[0-9A-Fa-f]{2})|(?<space>[bfnrtv0])|(?<break>\n)|(?<other>.))')
# Behind a question mark stands a branch of a condition and no member
$script:Member = "(?<![\w.`$-]|\?\s*)(?<key>[""']?)(?<name>$script:ShownName)\k<key>\s*:\s*(?=[""'``])"
$script:MemberPiece = [regex]::new("(?<member>$script:Member)|$script:Lexeme")
# What stands for a value in a text. The rule reads it as a word without a case
$script:Value = '{}'

function Get-ShownNamePattern
{
    <#
    .SYNOPSIS
    The pattern for the name of an attribute or of a property that shows a text.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    return $script:ShownName
}

function Get-EscapedText
{
    <#
    .SYNOPSIS
    The text that an escape of JavaScript stands for. Every escape for white space gives a space.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Text.RegularExpressions.Match]$Escape
    )

    if ($Escape.Groups['space'].Success)
    {
        return ' '
    }
    if (-not $Escape.Groups['code'].Success)
    {
        return $Escape.Groups['other'].Value
    }

    $code = [Convert]::ToInt32($Escape.Groups['code'].Value, 16)
    if ($code -gt 0x10FFFF)
    {
        return $Escape.Value
    }

    # One half of a pair is no character of its own, so only a longer code goes through the conversion
    return $code -gt 0xFFFF ? [char]::ConvertFromUtf32($code) : [string][char]$code
}

function Get-LiteralPart
{
    <#
    .SYNOPSIS
    The parts of the text of a string of JavaScript with their positions, in which a placeholder stands for each value.
    .DESCRIPTION
    Value is the expression behind such a placeholder.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Literal,

        [Parameter(Mandatory)]
        [int]$Position
    )

    $quote = $Literal[0] -eq '&' ? $Literal.IndexOf(';') + 1 : 1
    $content = $Literal.Substring($quote, $Literal.Length - 2 * $quote)

    return @(foreach ($piece in $script:LiteralPiece.Matches($content))
        {
            $text = $piece.Value
            $isValue = $piece.Groups['value'].Success -and $Literal[0] -eq '`'
            if ($text[0] -eq '\')
            {
                $text = Get-EscapedText -Escape $piece
            }
            elseif ($isValue)
            {
                $text = $script:Value
            }
            @{
                Text = $text
                Position = $Position + $quote + $piece.Index
                Value = $isValue ? $piece.Value.Substring(2, $piece.Length - 3) : ''
            }
        })
}

function Get-ExpressionLabel
{
    <#
    .SYNOPSIS
    The strings of an expression that gives a text, such as the two of a condition.
    .DESCRIPTION
    WholeStart says that a string which is the whole text starts it. Any other string can be a part of a text or a value to compare with.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ExpressionText,

        [Parameter(Mandatory)]
        [int]$Position,

        [Parameter(Mandatory)]
        [int[]]$LineStart,

        [int]$AlsoLine = 0,

        [switch]$WholeStart
    )

    $labels = [System.Collections.Generic.List[object]]::new()
    foreach ($literal in $script:Piece.Matches($ExpressionText))
    {
        # A string without its second quotation mark is no string
        $isOpen = $literal.Groups['string'].Success -and
        ($literal.Length -eq 1 -or $literal.Value[0] -ne $literal.Value[-1])
        if ($literal.Groups['comment'].Success -or $literal.Groups['regex'].Success -or $isOpen)
        {
            continue
        }

        $parts = @(Get-LiteralPart -Literal $literal.Value -Position ($Position + $literal.Index))
        if ($parts.Count -eq 0)
        {
            continue
        }

        $before = $ExpressionText.Substring(0, $literal.Index)
        $after = $ExpressionText.Substring($literal.Index + $literal.Length)
        $isWhole = $script:WholeStart.IsMatch($before) -and $script:WholeEnd.IsMatch($after)
        $text = @{
            Name = $Name
            TextPart = $parts
            LineStart = $LineStart
            AlsoLine = $AlsoLine
            OpenStart = -not ($WholeStart -and $isWhole)
        }
        $labels.Add((New-SiteLabel @text))

        foreach ($part in @($parts | Where-Object { $_.Value }))
        {
            # The expression starts behind the ${ of its placeholder
            $value = @{ ExpressionText = $part.Value; Position = $part.Position + 2 }
            $labels.AddRange(@(Get-ExpressionLabel -Name $Name -LineStart $LineStart -AlsoLine $AlsoLine @value))
        }
    }

    return $labels.ToArray()
}

function Get-MemberLabel
{
    <#
    .SYNOPSIS
    The texts in the script of a component: the strings of members such as label and title.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Text.RegularExpressions.Group]$ScriptBody,

        [Parameter(Mandatory)]
        [int[]]$LineStart
    )

    $labels = [System.Collections.Generic.List[object]]::new()
    $name = ''
    foreach ($piece in $script:MemberPiece.Matches($ScriptBody.Value))
    {
        if ($piece.Groups['member'].Success)
        {
            $name = $piece.Groups['name'].Value
            continue
        }

        # The string behind the name of a member is its value
        if ($name)
        {
            $text = @{
                Name = $name
                ExpressionText = $piece.Value
                Position = $ScriptBody.Index + $piece.Index
                LineStart = $LineStart
            }
            $labels.AddRange(@(Get-ExpressionLabel @text))
            $name = ''
        }
    }

    return $labels.ToArray()
}

Export-ModuleMember -Function 'Get-ExpressionLabel', 'Get-MemberLabel', 'Get-ShownNamePattern'
