# The Markdown scanning that the documentation check shares: the bounds of the front matter, the kind of every line, the headings and the anchors.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckLineKind.psm1')
Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')

$script:LineBreak = [regex]::new('\r?\n', 'CultureInvariant')
$script:Heading = [regex]::new('^ {0,3}(#{1,6})[ \t]+([^\r\n\u2028\u2029]*?)(?:[ \t]+#+)?[ \t]*\z', 'CultureInvariant')
# The id of any tag is an anchor, and the name only of the tag a, which can have both
$script:AnchorAttribute = [regex]::new(
    '(?<![a-z0-9_-])(?:id\s*=(?<=<[a-z][a-z0-9]*\s[^>]*)|name\s*=(?<=<a\s[^>]*))\s*["'']([^"'']+)["'']',
    'CultureInvariant, IgnoreCase')
$script:SlugLink = [regex]::new('!?\[([^\]]*)\]\([^)]*\)', 'CultureInvariant')
# GitHub keeps the text of a code span, so a tag counts only outside one
$script:SlugTag = [regex]::new("(?<code>$(Get-MarkdownCodeSpanPattern))|<[^>]+>", 'CultureInvariant')
$script:SlugDropped = [regex]::new('[^\p{L}\p{N}\p{M}\s_-]', 'CultureInvariant')
$script:SlugSpace = [regex]::new('\s', 'CultureInvariant')
$script:Surrogate = [regex]::new('[\uD800-\uDFFF]', 'CultureInvariant')
$script:SlugCategory = [System.Collections.Generic.HashSet[System.Globalization.UnicodeCategory]]::new(
    [System.Globalization.UnicodeCategory[]]@(
        'UppercaseLetter', 'LowercaseLetter', 'TitlecaseLetter', 'ModifierLetter', 'OtherLetter'
        'NonSpacingMark', 'SpacingCombiningMark', 'EnclosingMark'
        'DecimalDigitNumber', 'LetterNumber', 'OtherNumber'))

function ConvertTo-DocsCheckSlug
{
    <#
    .SYNOPSIS
    The GitHub anchor of a heading: lower case, punctuation removed except hyphens and underscores, spaces to hyphens.
    .DESCRIPTION
    A text with a letter outside the basic plane is read by code point, so that the letter stays.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Heading
    )

    $text = $script:SlugLink.Replace($Heading, '$1')
    $text = $script:SlugTag.Replace($text, '${code}').Trim().ToLowerInvariant()

    if (-not $script:Surrogate.IsMatch($text))
    {
        return $script:SlugSpace.Replace($script:SlugDropped.Replace($text, ''), '-')
    }

    $slug = [System.Text.StringBuilder]::new()
    foreach ($rune in $text.EnumerateRunes())
    {
        if ([System.Text.Rune]::IsWhiteSpace($rune))
        {
            $null = $slug.Append('-')
        }
        elseif ($rune.Value -eq 0x5F -or $rune.Value -eq 0x2D -or
            $script:SlugCategory.Contains([System.Text.Rune]::GetUnicodeCategory($rune)))
        {
            $null = $slug.Append($rune.ToString())
        }
    }

    return $slug.ToString()
}

function Measure-DocsCheckCharacter
{
    <#
    .SYNOPSIS
    The number of characters of a text, counted as code points, so that an emoji is one character.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $count = 0
    foreach ($rune in $Text.EnumerateRunes())
    {
        $count++
    }

    return $count
}

function Get-DocsCheckDocumentFolder
{
    <#
    .SYNOPSIS
    The folder of documents that holds a root-relative path: docs, one of Folders, or an empty text for a file outside all of them.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [AllowEmptyCollection()]
        [string[]]$Folders = @()
    )

    foreach ($folder in @('docs') + $Folders)
    {
        if ($Path -cmatch "^$([regex]::Escape($folder))/")
        {
            return $folder
        }
    }

    return ''
}

function ConvertTo-DocsCheckDocument
{
    <#
    .SYNOPSIS
    Parses the text of a Markdown file into its lines, front matter bounds, headings and anchors.
    .DESCRIPTION
    ByteCount is the size of the file, and the size of the text in UTF-8 when omitted.
    Folders are the folders of documents beside docs/.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, Folder, Lines, Kind, Html, BodyStart, HasFrontMatter, FrontMatterEnd, Headings, Anchors and Bytes.
    Folder is the folder of documents that holds the file, or an empty text.
    Kind and Html are the arrays of Get-DocsCheckLineKind, one entry for each line.
    FrontMatterEnd is the index of the closing line, and -1 when the front matter is absent or not closed.
    Headings have Line, Level and Text, and Bytes is the size of the file.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [int]$ByteCount = -1,

        [AllowEmptyCollection()]
        [string[]]$Folders = @()
    )

    if ($ByteCount -lt 0)
    {
        $ByteCount = [System.Text.Encoding]::UTF8.GetByteCount($Text)
    }
    if ($Text.Length -gt 0 -and $Text[0] -eq [char]0xFEFF)
    {
        $Text = $Text.Substring(1)
    }
    $lines = $script:LineBreak.Split($Text)

    $bodyStart = 0
    $frontMatterEnd = -1
    $hasFrontMatter = $lines[0].Trim() -ceq '---'
    if ($hasFrontMatter)
    {
        for ($i = 1; $i -lt $lines.Length; $i++)
        {
            if ($lines[$i].Trim() -ceq '---')
            {
                $frontMatterEnd = $i
                $bodyStart = $i + 1
                break
            }
        }
    }

    $scanned = Get-DocsCheckLineKind -Lines $lines -BodyStart $bodyStart

    $headings = [System.Collections.Generic.List[object]]::new()
    $anchors = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $used = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    for ($i = $bodyStart; $i -lt $lines.Length; $i++)
    {
        if ($scanned.Kind[$i] -ceq 'fence')
        {
            continue
        }
        $heading = if ($lines[$i].Contains('#')) { $script:Heading.Match($lines[$i]) } else { $null }
        if ($null -ne $heading -and $heading.Success)
        {
            $slug = ConvertTo-DocsCheckSlug -Heading $heading.Groups[2].Value
            $unique = $slug
            for ($n = 1; $used.Contains($unique); $n++)
            {
                $unique = "$slug-$n"
            }
            $null = $used.Add($unique)
            $null = $anchors.Add($unique)
            $headings.Add([pscustomobject]@{
                    Line = $i + 1
                    Level = $heading.Groups[1].Length
                    Text = $heading.Groups[2].Value.Trim()
                })
        }
        if ($lines[$i].Contains('<'))
        {
            foreach ($attribute in $script:AnchorAttribute.Matches((Hide-MarkdownCode -Line $lines[$i])))
            {
                $null = $anchors.Add($attribute.Groups[1].Value.ToLowerInvariant())
            }
        }
    }

    return [pscustomobject]@{
        Path = $Path
        Folder = Get-DocsCheckDocumentFolder -Path $Path -Folders $Folders
        Lines = $lines
        Kind = $scanned.Kind
        Html = $scanned.Html
        BodyStart = $bodyStart
        HasFrontMatter = $hasFrontMatter
        FrontMatterEnd = $frontMatterEnd
        Headings = $headings.ToArray()
        Anchors = $anchors
        Bytes = $ByteCount
    }
}

Export-ModuleMember -Function ConvertTo-DocsCheckSlug, Measure-DocsCheckCharacter, Get-DocsCheckDocumentFolder,
ConvertTo-DocsCheckDocument
