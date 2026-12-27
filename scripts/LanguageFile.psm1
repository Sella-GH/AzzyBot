# The English language files of an interface (.resw, .resx and .json): which files they are, their texts, and the texts that keep their form.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionRepository.psm1')
Import-Module (Join-Path $PSScriptRoot 'CSharpCodeView.psm1')

# A .resw file by its folder or its suffix, a .resx file by its suffix or without one, because its file without a language is the English source, and a .json file by its folder, its name or its suffix
$script:EnglishFile = @(
    [regex]::new('(?:(?:^|/)en(?:[-_](?:gb|us))?/[^/]+|\.en(?:[-_](?:gb|us))?)\.resw\z', 'IgnoreCase')
    [regex]::new('\.en(?:-[a-z]{2})?\.resx\z', 'IgnoreCase')
    [regex]::new('(?<!\.[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*)\.resx\z')
    [regex]::new('(?:^|/)(?:en(?:[-_](?:gb|us))?/[^/]+|(?:[^/]*\.)?en(?:[-_](?:gb|us))?)\.json\z', 'IgnoreCase')
)
$script:JsonText = [regex]::new('"(?<text>(?:[^"\\]|\\.)*)"(?<colon>\s*:)?')
$script:EntryStart = [regex]::new('<data\s+name="(?<name>[^"]+)"[^>]*')
# An entry with a type holds a file or a value and no text
$script:EntryType = [regex]::new('\s(?:mime)?type="')
$script:NoTranslate = [regex]::new('<comment>\s*no-translate\s*</comment>', 'IgnoreCase')

function Test-LanguageFile
{
    <#
    .SYNOPSIS
    Whether a file holds the English texts of an interface.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    return @($script:EnglishFile | Where-Object { $_.IsMatch($RelativePath) }).Count -gt 0
}

function New-LanguageText
{
    <#
    .SYNOPSIS
    A text of a language file.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'It returns an object and changes nothing (2026-12-26).')]
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Name,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$TextPart,

        [int]$AlsoLine = 0,

        [switch]$KeepsForm
    )

    return [pscustomobject]@{ Name = $Name; Part = $TextPart; AlsoLine = $AlsoLine; KeepsForm = [bool]$KeepsForm }
}

function Get-JsonText
{
    <#
    .SYNOPSIS
    The texts of a language file in JSON, each under the key that stands before it.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    [int[]]$lineStart = @(Get-LineStart -Lines $Lines)
    $key = ''
    foreach ($entry in $script:JsonText.Matches($Lines -join "`n"))
    {
        $value = $entry.Groups['text'].Value
        if ($value.Contains('\'))
        {
            try
            {
                $value = """$value""" | ConvertFrom-Json -NoEnumerate -DateKind String
            }
            catch [System.ArgumentException]
            {
                # The text stays as it is written, because whoever loads the file reports a wrong escape
                $value = $entry.Groups['text'].Value
            }
        }
        if ($entry.Groups['colon'].Success)
        {
            $key = $value
        }
        # A key with a dollar sign belongs to the file, such as $schema
        elseif ($key -cnotmatch '^\$')
        {
            $line = Get-LineNumber -LineStart $lineStart -Offset $entry.Index
            New-LanguageText -Name $key -TextPart ([pscustomobject]@{ Line = $line; Text = $value })
        }
    }
}

function Get-ResourceText
{
    <#
    .SYNOPSIS
    The texts of a .resw or .resx file.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    # The comment at the start of a .resx file shows entries as an example
    $inComment = $false
    $inValue = $false
    $entry = $null
    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        $line = $Lines[$n]
        if (-not $inValue -and ($inComment -or $line -match '^\s*<!--'))
        {
            $inComment = $line -notmatch '-->'
            continue
        }

        $start = $script:EntryStart.Match($line)
        if (-not $inValue -and $start.Success)
        {
            $entry = @{
                Name = [System.Net.WebUtility]::HtmlDecode($start.Groups['name'].Value)
                TextPart = [System.Collections.Generic.List[object]]::new()
                AlsoLine = $n + 1
                KeepsForm = $false
            }
            $isText = -not $script:EntryType.IsMatch($start.Value)
        }
        if ($null -eq $entry)
        {
            continue
        }

        $opening = $line.IndexOf('<value>', [System.StringComparison]::Ordinal)
        if ($inValue -or $opening -ge 0)
        {
            $from = $inValue ? 0 : $opening + '<value>'.Length
            $closing = $line.IndexOf('</value>', $from, [System.StringComparison]::Ordinal)
            $inValue = $closing -lt 0
            $text = $line.Substring($from, ($inValue ? $line.Length : $closing) - $from)
            $entry.TextPart.Add([pscustomobject]@{
                    Line = $n + 1
                    Text = [System.Net.WebUtility]::HtmlDecode($text)
                })
        }
        if (-not $inValue -and $script:NoTranslate.IsMatch($line))
        {
            $entry.KeepsForm = $true
        }
        if (-not $inValue -and $line -cmatch '</data>')
        {
            if ($isText)
            {
                New-LanguageText @entry
            }
            $entry = $null
        }
    }
}

function Get-LanguageText
{
    <#
    .SYNOPSIS
    The texts of an English language file.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name, the key, Part, the Line and the Text of each line of the text, AlsoLine, the line where the entry starts or 0, and KeepsForm, whether a comment no-translate stands in the entry.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Extension
    )

    if ($Lines.Count -eq 0)
    {
        return
    }

    return $Extension -eq '.json' ? (Get-JsonText -Lines $Lines) : (Get-ResourceText -Lines $Lines)
}

function Get-SourceVerbatimName
{
    <#
    .SYNOPSIS
    The names that the source of another English file marks no-translate, and none for any other file.
    .DESCRIPTION
    The source is the en-gb file of a .resw file, and the file without a language of a .resx file.
    Only the source carries the marker, and such a value is the same in every locale.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$RelativePath,

        [switch]$Staged
    )

    $source = $null
    $folder = [regex]::Match($RelativePath, '^(?<prefix>(?:.*/)?)(?<locale>en(?:[-_]us)?)/(?<file>[^/]+\.resw)\z', 'IgnoreCase')
    $suffix = [regex]::Match($RelativePath, '^(?<stem>.+)\.(?<locale>en(?:[-_]us)?)\.resw\z', 'IgnoreCase')
    $language = [regex]::Match($RelativePath, '^(?<stem>.+)\.en(?:-[a-z]{2})?\.resx\z', 'IgnoreCase')
    if ($folder.Success)
    {
        $source = "$($folder.Groups['prefix'].Value)en-gb/$($folder.Groups['file'].Value)"
    }
    elseif ($suffix.Success)
    {
        $source = "$($suffix.Groups['stem'].Value).en-gb.resw"
    }
    elseif ($language.Success)
    {
        $source = "$($language.Groups['stem'].Value).resx"
    }

    if (-not $source)
    {
        return
    }

    # The folder may be spelt en-GB on a case-sensitive file system. With -Staged the source comes from the index, like the file it serves
    $read = $null
    foreach ($candidate in @($source, ($source -creplace 'en-gb', 'en-GB')))
    {
        $read = Read-ConventionLine -Root $Root -RelativePath $candidate -Staged:$Staged
        if ($null -ne $read)
        {
            break
        }
    }
    if ($null -eq $read)
    {
        return
    }

    foreach ($entry in Get-LanguageText -Lines $read.Line -Extension ([System.IO.Path]::GetExtension($source)))
    {
        if ($entry.KeepsForm)
        {
            $entry.Name
        }
    }
}

Export-ModuleMember -Function Test-LanguageFile, Get-LanguageText, Get-SourceVerbatimName
