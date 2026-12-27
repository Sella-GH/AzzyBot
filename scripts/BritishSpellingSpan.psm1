# The span that the extractors of the British spelling check return: the prose of one line with the kind of its text.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:CodeSpan = [regex]::new('`[^`]*`', 'CultureInvariant')
$script:NotLineFeed = [regex]::new('[^\n]', 'CultureInvariant')
$script:Blank = [System.Text.RegularExpressions.MatchEvaluator] { param($match) $script:NotLineFeed.Replace($match.Value, ' ') }

function Clear-SpellingPattern
{
    <#
    .SYNOPSIS
    The text with every match of the expression turned into spaces, which keeps its length and its line feeds.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory)]
        [regex]$Pattern
    )

    return $Pattern.Replace($Text, $script:Blank)
}

function Clear-SpellingCodeSpan
{
    <#
    .SYNOPSIS
    The text without what stands between two backticks, which is code.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    if ($Text.IndexOf('`', [System.StringComparison]::Ordinal) -lt 0)
    {
        return $Text
    }

    return Clear-SpellingPattern -Text $Text -Pattern $script:CodeSpan
}

function New-SpellingSpan
{
    <#
    .SYNOPSIS
    The spans of a text that starts on the line LineNumber, one for each of its lines that is not blank.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Text, Kind and Hyphenated.
    .PARAMETER Kind
    What the text is: text, comment, string, attribute or message.
    .PARAMETER Hyphenated
    The text is one of names, such as a list of classes, so that a word that a hyphen joins to another one is no prose.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory)]
        [int]$LineNumber,

        [Parameter(Mandatory)]
        [ValidateSet('text', 'comment', 'string', 'attribute', 'message')]
        [string]$Kind,

        [switch]$Hyphenated
    )

    $number = $LineNumber
    foreach ($part in $Text.Split("`n"))
    {
        if (-not [string]::IsNullOrWhiteSpace($part))
        {
            [pscustomobject]@{ Line = $number; Text = $part; Kind = $Kind; Hyphenated = [bool]$Hyphenated }
        }
        $number++
    }
}

Export-ModuleMember -Function Clear-SpellingPattern, Clear-SpellingCodeSpan, New-SpellingSpan
