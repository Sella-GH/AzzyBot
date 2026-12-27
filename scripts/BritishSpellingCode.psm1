# The prose of code for the British spelling check: the comments of every language that the rules read, the strings of C# and the messages of scripts.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'BritishSpellingSpan.psm1')
Import-Module (Join-Path $PSScriptRoot 'CommentSemicolonRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'CommentText.psm1')
Import-Module (Join-Path $PSScriptRoot 'CSharpCodeView.psm1')
Import-Module (Join-Path $PSScriptRoot 'UserTextScriptRule.psm1')

# A string that an attribute of serialisation, configuration, routing or suppression takes first is a key or a category, not prose
$script:Contract = [regex]::new(
    '\b(?:SuppressMessage|JsonPropertyName|JsonProperty|JsonPropertyOrder|JsonInclude|ConfigurationKeyName|Column|ForeignKey|Table|Route|EndpointName|Key)\s*\(\s*\z',
    'CultureInvariant')
# In a comment, the value of such an XML attribute and the name after such a tag of the help of a script name code
$script:CommentName = [regex]::new(
    '(?<=\b(?:cref|name|langword|href)=")[^"\r\n]*(?=")|(?m)(?<=^[ \t]*\.(?:PARAMETER|FORWARDHELPTARGETNAME)[ \t]+)\S+',
    'CultureInvariant')
# In .editorconfig the first ## line above a setting is the title of its rule, spelled as the owner of the rule spells it
$script:RuleTitle = [regex]::new('(?m)(?<!^[ \t]*#[^\n]*\n)^[ \t]*##[^\n]*', 'CultureInvariant')
# The comment that the designer writes into every resource file of XML
$script:ResourceHeader = [regex]::new('<!--\s*Microsoft ResX Schema[\s\S]*?-->', 'CultureInvariant')
# An escape such as \n would join its letter to the next word. A doubled backslash is one character and starts none
$script:Escape = [regex]::new('\\\\|\\[0abfnrtv]', 'CultureInvariant')
$script:BlankEscape = [System.Text.RegularExpressions.MatchEvaluator] {
    param($match)
    if ($match.Value -ceq '\\') { $match.Value } else { '  ' }
}
# The same in a double-quoted string of PowerShell, where a backtick starts an escape
$script:PowerShellEscape = [regex]::new('`[0abefnrtv]', 'CultureInvariant')

function Clear-CSharpHole
{
    <#
    .SYNOPSIS
    An interpolated string literal with the code of its holes turned into spaces.
    .DESCRIPTION
    Dollar is the number of $ in front of the literal, and a hole takes that many braces.
    With one, {{ and }} are braces of the text.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Token,

        [Parameter(Mandatory)]
        [int]$Dollar
    )

    $body = '(?>[^{}]+|\{(?<deep>)|\}(?<-deep>))*(?(deep)(?!))'
    $pattern = if ($Dollar -eq 1) { "\{\{|\}\}|(?<hole>\{$body\})" } else { "(?<!\{)(?<hole>\{{$Dollar}(?!\{)$body\}{$Dollar})" }

    return [regex]::Replace($Token, $pattern,
        { param($match) if ($match.Groups['hole'].Success) { $match.Value -replace '[^\n]', ' ' } else { $match.Value } })
}

function Get-CommentSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the comments of a file, from their texts joined by line feeds, one line of the text for each line of the file.
    .DESCRIPTION
    Code in a comment is left out: a backtick span, <c>, <code>, <example> and the names that XML documentation and the help of a script take.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Text, Kind and Hyphenated.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Comment
    )

    $text = Clear-CommentException -Comment $Comment
    $text = Clear-SpellingPattern -Text $text -Pattern $script:CommentName

    New-SpellingSpan -Text $text -LineNumber 1 -Kind comment
}

function Get-CSharpSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the comments and the string literals of a C# file.
    .DESCRIPTION
    The holes of an interpolated string are code, and a literal of a contract attribute is a key, so neither is prose.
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
    $view = Get-CodeView -Text $text
    Get-CommentSpellingSpan -Comment $view.Comment

    [int[]]$lineStart = @(Get-LineStart -Lines $Lines)
    foreach ($literal in $view.Strings.GetEnumerator())
    {
        $offset = $literal.Key
        $from = [Math]::Max(0, $offset - 80)
        if ($script:Contract.IsMatch($text.Substring($from, $offset - $from)))
        {
            continue
        }

        $token = $literal.Value
        $quote = $token.IndexOf('"', [System.StringComparison]::Ordinal)
        $prefix = $token.Substring(0, $quote)
        $dollar = $prefix.Length - $prefix.Replace('$', '').Length
        if ($dollar -gt 0)
        {
            $token = Clear-CSharpHole -Token $token -Dollar $dollar
        }
        # A verbatim and a raw string have no escapes
        if (-not $prefix.Contains('@') -and $literal.Value.Substring($quote) -cnotmatch '^"""' -and $token.Contains('\'))
        {
            $token = $script:Escape.Replace($token, $script:BlankEscape)
        }
        $token = Clear-SpellingCodeSpan -Text $token

        # A literal without white space, such as a header name, is one of names
        $line = Get-LineNumber -LineStart $lineStart -Offset $offset
        New-SpellingSpan -Text $token -LineNumber $line -Kind string -Hyphenated:($token -notmatch '\s')
    }
}

function Get-CodeSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the comments of a file that is not C#, and of the messages of a PowerShell script or a Git hook.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Text, Kind and Hyphenated.
    .PARAMETER Extension
    The extension by which the comments are read, from Get-CommentExtension.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Extension
    )

    $generated = @{ '.editorconfig' = $script:RuleTitle; '.resx' = $script:ResourceHeader }[$Extension]
    $source = if ($generated)
    {
        (Clear-SpellingPattern -Text ($Lines -join "`n") -Pattern $generated).Split("`n")
    }
    else { $Lines }
    Get-CommentSpellingSpan -Comment (@(Get-CommentText -Lines $source -Extension $Extension) -join "`n")

    foreach ($message in Get-ScriptMessage -Lines $Lines -RelativePath $RelativePath)
    {
        $text = $message.Text
        if ($text -cmatch '^@?"')
        {
            $text = $script:PowerShellEscape.Replace($text, '  ')
            if ($Extension -eq '.sh')
            {
                $text = $script:Escape.Replace($text, $script:BlankEscape)
            }
        }
        New-SpellingSpan -Text (Clear-SpellingCodeSpan -Text $text) -LineNumber $message.Line -Kind message
    }
}

Export-ModuleMember -Function Get-CSharpSpellingSpan, Get-CodeSpellingSpan, Get-CommentSpellingSpan
