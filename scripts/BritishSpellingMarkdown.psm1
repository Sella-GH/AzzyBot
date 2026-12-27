# The prose of a Markdown file for the British spelling check: no code, no link targets and no paths of the front matter.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'BritishSpellingSpan.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckMarkdown.psm1')
Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')

# The keys of the front matter that hold globs and paths of files, which name code
$script:PathKey = [regex]::new('^(covers|superseded_by):', 'CultureInvariant')
$script:ListEntry = [regex]::new('^\s+-\s', 'CultureInvariant')
# Bounded, so that a long run of opening brackets without a closing one costs no quadratic time
$script:Link = [regex]::new('\[(?<text>[^\]]{0,2000})\]\((?<target>[^)]{0,2000})\)', 'CultureInvariant')
$script:Reference = [regex]::new('(?<=\])\[[^\]\n]{1,200}\]', 'CultureInvariant')
$script:Definition = [regex]::new("(?m)^[ \t]{0,3}$(Get-MarkdownDefinitionPattern)", 'CultureInvariant')
# The value of an attribute of an HTML tag names something, except for the two that a person reads
$script:HtmlTag = [regex]::new('<[A-Za-z][^<>]*>', 'CultureInvariant')
$script:HtmlValue = [regex]::new('(?<!\b(?:alt|title))\s*=\s*(?:"[^"]*"|''[^'']*'')', 'IgnoreCase, CultureInvariant')
$script:CodeSpan = [regex]::new((Get-MarkdownCodeSpanPattern), 'CultureInvariant')
# A blank line ends a paragraph, and no code span reaches over it
$script:ParagraphBreak = [regex]::new('(\n[ \t]*(?=\n))', 'CultureInvariant')

function Clear-MarkdownTarget
{
    <#
    .SYNOPSIS
    A link with its target turned into spaces, and its text as well when that is the path of the target or its last segment.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Text.RegularExpressions.Match]$Match
    )

    $text = $Match.Groups['text'].Value
    $target = $Match.Groups['target'].Value
    $path = ($target -split '[#?]')[0] -replace '/$' -replace '^\./'
    $last = @($path -split '/')[-1]
    if ($last -ne '' -and (($text -replace '/$') -ceq $last -or ($text -replace '/$' -replace '^\./') -ceq $path))
    {
        $text = $text -replace '[^\n]', ' '
    }

    return '[' + $text + '](' + ($target -replace '[^\n]', ' ') + ')'
}

function Get-MarkdownSpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the prose of a Markdown file.
    .DESCRIPTION
    Fenced and indented code, code spans, the targets of links and a link text that is a path of its target are no prose, and neither are the values of covers and superseded_by in the front matter.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Text, Kind and Hyphenated.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $document = ConvertTo-DocsCheckDocument -Path $RelativePath -Text ($Lines -join "`n")
    $prose = [string[]]::new($document.Lines.Length)
    $inPathList = $false
    for ($n = 0; $n -lt $document.Lines.Length; $n++)
    {
        $text = $document.Lines[$n]
        if ($document.Kind[$n] -ceq 'fence')
        {
            $text = ''
        }
        elseif ($document.Kind[$n] -ceq 'fm')
        {
            $key = $script:PathKey.Match($text)
            if ($key.Success)
            {
                $inPathList = $true
                $text = $key.Value
            }
            elseif ($inPathList -and $script:ListEntry.IsMatch($text))
            {
                $text = ''
            }
            else
            {
                $inPathList = $false
            }
        }
        $prose[$n] = $text
    }

    $joined = $prose -join "`n"
    $joined = $script:HtmlTag.Replace($joined, { param($match) $script:HtmlValue.Replace($match.Value, '') })
    $joined = $script:Link.Replace($joined, { param($match) Clear-MarkdownTarget -Match $match })
    $joined = $script:Reference.Replace($joined, '')
    $joined = $script:Definition.Replace($joined,
        { param($match) $match.Value.Substring(0, $match.Groups[1].Index - $match.Index) })
    if ($joined.IndexOf('`', [System.StringComparison]::Ordinal) -ge 0)
    {
        $joined = @(foreach ($paragraph in $script:ParagraphBreak.Split($joined))
            {
                Clear-SpellingPattern -Text $paragraph -Pattern $script:CodeSpan
            }) -join ''
    }

    New-SpellingSpan -Text $joined -LineNumber 1 -Kind text
}

Export-ModuleMember -Function Get-MarkdownSpellingSpan
