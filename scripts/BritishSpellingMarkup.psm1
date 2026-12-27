# The prose of markup and data for the British spelling check: the texts of the views of an interface, of string resources and of message files.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'BritishSpellingSpan.psm1')
Import-Module (Join-Path $PSScriptRoot 'CSharpCodeView.psm1')

$script:XmlComment = [regex]::new('<!--[\s\S]*?-->', 'CultureInvariant')
# The attributes of a view whose value a person reads
$script:ViewText = [regex]::new(
    '\b(?:Text|Content|OnContent|OffContent|Header|Title|Description|PlaceholderText|ToolTipService\.ToolTip|ToolTip\.Tip|AutomationProperties\.(?:Name|HelpText))="(?<value>[^"]*)"',
    'CultureInvariant')
$script:Data = [regex]::new('<data\b(?<attributes>[^>]*)>(?<body>[\s\S]*?)</data>', 'CultureInvariant')
$script:DataText = [regex]::new('<(?<name>value|comment)>(?<text>[\s\S]*?)</\k<name>>', 'CultureInvariant')
$script:DataType = [regex]::new('\btype\s*=', 'CultureInvariant')
# A string of JSON that a colon follows is a key and no value
$script:JsonString = [regex]::new('"(?:\\.|[^"\\\n])*"', 'CultureInvariant')
$script:JsonKey = [regex]::new('\G\s*:', 'CultureInvariant')
$script:JsonEscape = [regex]::new('\\\\|\\[bfnrt]', 'CultureInvariant')
$script:BlankEscape = [System.Text.RegularExpressions.MatchEvaluator] {
    param($match)
    if ($match.Value -ceq '\\') { $match.Value } else { '  ' }
}

function Get-ViewSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the attributes of a view that hold a text for people, without the markup extensions such as {Binding}.
    .DESCRIPTION
    The comments of the file are read like those of any other code.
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

    $text = Clear-SpellingPattern -Text ($Lines -join "`n") -Pattern $script:XmlComment
    [int[]]$lineStart = @(Get-LineStart -Lines $Lines)
    foreach ($match in $script:ViewText.Matches($text))
    {
        $value = $match.Groups['value']
        if ($value.Value -cnotmatch '^\{')
        {
            $line = Get-LineNumber -LineStart $lineStart -Offset $value.Index
            New-SpellingSpan -Text (Clear-SpellingCodeSpan -Text $value.Value) -LineNumber $line -Kind attribute
        }
    }
}

function Get-ResourceSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the <value> and the <comment> of every text entry of a string resource file.
    .DESCRIPTION
    A <data> with a type is an image or another resource that is no text, the <resheader> values name types, and an entry inside an XML comment is an example.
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

    $text = Clear-SpellingPattern -Text ($Lines -join "`n") -Pattern $script:XmlComment
    [int[]]$lineStart = @(Get-LineStart -Lines $Lines)
    foreach ($data in $script:Data.Matches($text))
    {
        if ($script:DataType.IsMatch($data.Groups['attributes'].Value))
        {
            continue
        }

        foreach ($part in $script:DataText.Matches($data.Groups['body'].Value))
        {
            $content = $part.Groups['text']
            $number = Get-LineNumber -LineStart $lineStart -Offset ($data.Groups['body'].Index + $content.Index)
            $kind = if ($part.Groups['name'].Value -ceq 'value') { 'string' } else { 'comment' }
            New-SpellingSpan -Text (Clear-SpellingCodeSpan -Text $content.Value) -LineNumber $number -Kind $kind
        }
    }
}

function Get-MessageFileSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the string values of a JSON message file, never of its keys, which are identifiers.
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

    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        foreach ($match in $script:JsonString.Matches($Lines[$n]))
        {
            if ($script:JsonKey.IsMatch($Lines[$n], $match.Index + $match.Length))
            {
                continue
            }

            $value = $script:JsonEscape.Replace($match.Value, $script:BlankEscape)
            New-SpellingSpan -Text (Clear-SpellingCodeSpan -Text $value) -LineNumber ($n + 1) -Kind string
        }
    }
}

Export-ModuleMember -Function Get-ViewSpellingSpan, Get-ResourceSpellingSpan, Get-MessageFileSpellingSpan
