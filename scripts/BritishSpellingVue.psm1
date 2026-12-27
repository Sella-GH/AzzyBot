# The prose of a single-file component (.vue) for the British spelling check: its comments, the texts of its template and the sentences in the strings of its scripts.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'BritishSpellingCode.psm1')
Import-Module (Join-Path $PSScriptRoot 'BritishSpellingSpan.psm1')
Import-Module (Join-Path $PSScriptRoot 'CommentText.psm1')
Import-Module (Join-Path $PSScriptRoot 'CSharpCodeView.psm1')
Import-Module (Join-Path $PSScriptRoot 'JavaScriptLexeme.psm1')

$script:Script = [regex]::new('<script[^>]*>(?<body>[\s\S]*?)</script>', 'CultureInvariant')
$script:Style = [regex]::new('<style[^>]*>(?<body>[\s\S]*?)</style>', 'CultureInvariant')
$script:Template = [regex]::new('<template[^>]*>(?<body>[\s\S]*)</template>', 'CultureInvariant')
$script:Tag = [regex]::new('<!--[\s\S]*?-->|</?[A-Za-z](?:[^<>"'']|"[^"]*"|''[^'']*'')*>', 'CultureInvariant')
$script:Interpolation = [regex]::new('\{\{[\s\S]*?\}\}', 'CultureInvariant')
# A plain attribute only, never one that is bound to an expression (:title, v-bind:title, @title) and no other one that ends alike (data-title)
$script:TemplateText = [regex]::new('(?<![\w:.@#-])(?:label|title|description|placeholder|help|alt)="(?<value>[^"]*)"', 'CultureInvariant')
$script:Lexeme = [regex]::new((Get-JavaScriptLexemePattern), 'CultureInvariant')
$script:Sentence = [regex]::new('\S\s+\S', 'CultureInvariant')
$script:Escape = [regex]::new('\\\\|\\[bfnrtv]', 'CultureInvariant')
$script:BlankEscape = [System.Text.RegularExpressions.MatchEvaluator] {
    param($match)
    if ($match.Value -ceq '\\') { $match.Value } else { '  ' }
}

function Get-ScriptBlockSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the code of a script block that starts on the line LineNumber: its comments and the strings that read as a sentence.
    .DESCRIPTION
    A string without white space between two words is code, such as a route or a value of an enumeration, and the holes of a template literal are code too.
    A hyphenated word of such a string is a name, as in a list of classes.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Code,

        [Parameter(Mandatory)]
        [int]$LineNumber
    )

    [int[]]$lineStart = @(Get-LineStart -Lines $Code.Split("`n"))
    foreach ($lexeme in $script:Lexeme.Matches($Code))
    {
        $number = $LineNumber - 1 + (Get-LineNumber -LineStart $lineStart -Offset $lexeme.Index)
        if ($lexeme.Groups['comment'].Success)
        {
            foreach ($span in Get-CommentSpellingSpan -Comment $lexeme.Value)
            {
                $span.Line += $number - 1
                $span
            }
            continue
        }
        if ($lexeme.Groups['regex'].Success)
        {
            continue
        }

        $token = [System.Text.StringBuilder]::new($lexeme.Value)
        foreach ($hole in $lexeme.Groups['hole'].Captures)
        {
            $blank = $hole.Value -replace '[^\n]', ' '
            $null = $token.Remove($hole.Index - $lexeme.Index, $hole.Length).Insert($hole.Index - $lexeme.Index, $blank)
        }
        # The quotes turn into spaces, so that a template literal is no code span as a whole
        $body = " $($token.ToString().Substring(1) -replace '["''`]$') "
        if ($script:Sentence.IsMatch($body))
        {
            $body = $script:Escape.Replace($body, $script:BlankEscape)
            New-SpellingSpan -Text (Clear-SpellingCodeSpan -Text $body) -LineNumber $number -Kind string -Hyphenated
        }
    }
}

function Get-TemplateSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the body of the template that starts on the line LineNumber: the text between its tags and its plain text attributes.
    .DESCRIPTION
    The interpolations {{ }} and every bound attribute are code.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Body,

        [Parameter(Mandatory)]
        [int]$LineNumber
    )

    [int[]]$lineStart = @(Get-LineStart -Lines $Body.Split("`n"))
    $between = Clear-SpellingPattern -Text $Body -Pattern $script:Tag
    $between = Clear-SpellingPattern -Text $between -Pattern $script:Interpolation
    New-SpellingSpan -Text (Clear-SpellingCodeSpan -Text $between) -LineNumber $LineNumber -Kind text

    foreach ($tag in $script:Tag.Matches($Body))
    {
        if ($tag.Value -cmatch '^<!--')
        {
            continue
        }
        foreach ($match in $script:TemplateText.Matches($tag.Value))
        {
            $value = $match.Groups['value']
            $number = $LineNumber - 1 + (Get-LineNumber -LineStart $lineStart -Offset ($tag.Index + $value.Index))
            New-SpellingSpan -Text (Clear-SpellingCodeSpan -Text $value.Value) -LineNumber $number -Kind attribute
        }
    }
}

function Get-VueSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of a .vue file: the HTML comments, the comments and sentences of the scripts, the comments of the styles and the texts of the template.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Text, Kind and Hyphenated.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $text = $Lines -join "`n"
    [int[]]$lineStart = @(Get-LineStart -Lines $Lines)
    $markup = Clear-SpellingPattern -Text $text -Pattern $script:Script
    $markup = Clear-SpellingPattern -Text $markup -Pattern $script:Style
    # Read as a view, a component has the comments of HTML only
    Get-CommentSpellingSpan -Comment (@(Get-CommentText -Lines $markup.Split("`n") -Extension '.xaml') -join "`n")

    foreach ($block in $script:Script.Matches($text))
    {
        $line = Get-LineNumber -LineStart $lineStart -Offset $block.Groups['body'].Index
        Get-ScriptBlockSpellingSpan -Code $block.Groups['body'].Value -LineNumber $line
    }

    foreach ($block in $script:Style.Matches($text))
    {
        $start = Get-LineNumber -LineStart $lineStart -Offset $block.Groups['body'].Index
        $comment = @(Get-CommentText -Lines $block.Groups['body'].Value.Split("`n") -Extension '.css') -join "`n"
        foreach ($span in Get-CommentSpellingSpan -Comment $comment)
        {
            $span.Line += $start - 1
            $span
        }
    }

    $template = $script:Template.Match($markup)
    if ($template.Success)
    {
        $line = Get-LineNumber -LineStart $lineStart -Offset $template.Groups['body'].Index
        Get-TemplateSpellingSpan -Body $template.Groups['body'].Value -LineNumber $line
    }
}

Export-ModuleMember -Function Get-VueSpellingSpan
