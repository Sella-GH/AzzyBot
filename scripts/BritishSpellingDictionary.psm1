# The word pairs of scripts/british-spelling.json: where each word counts, and the American words of one text.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:DictionaryPath = Join-Path $PSScriptRoot 'british-spelling.json'
$script:Dictionary = $null

function Get-SpellingDictionary
{
    <#
    .SYNOPSIS
    The word pairs of the dictionary.
    .DESCRIPTION
    The file is read and the expression compiled once in a session.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Entry, a table from the American word in any letter case to its pair, and Pattern, one expression that finds every one of them as a whole word.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param()

    if ($null -eq $script:Dictionary)
    {
        $data = [System.IO.File]::ReadAllText($script:DictionaryPath) | ConvertFrom-Json -AsHashtable
        $entry = [System.Collections.Generic.Dictionary[string, hashtable]]::new(
            [System.StringComparer]::OrdinalIgnoreCase)
        foreach ($item in @($data['tier1']) + @($data['tier2']))
        {
            $entry.Add($item['american'], $item)
        }
        $words = @(foreach ($american in $entry.Keys) { [regex]::Escape($american) }) -join '|'
        $options = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant, Compiled'
        $script:Dictionary = [pscustomobject]@{
            Entry = $entry
            Pattern = [regex]::new("\b(?:$words)\b", $options)
        }
    }

    return $script:Dictionary
}

function ConvertTo-SpellingCase
{
    <#
    .SYNOPSIS
    The British word in the capitals of the American one: all of them, the first one, or none.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Original,

        [Parameter(Mandatory)]
        [string]$Replacement
    )

    if ($Original -ceq $Original.ToUpperInvariant())
    {
        return $Replacement.ToUpperInvariant()
    }
    if ([char]::IsUpper($Original[0]))
    {
        return [string][char]::ToUpperInvariant($Replacement[0]) + $Replacement.Substring(1)
    }

    return $Replacement
}

function Find-SpellingWord
{
    <#
    .SYNOPSIS
    The American words of one piece of text that count there.
    .DESCRIPTION
    Extension is that of the file and Kind that of the text: text, comment, string, attribute or message.
    A word of tier2 counts only where its keys of the dictionary allow it.
    A word that a hyphen joins to something is a name, not prose, where the dictionary counts it only for the kind of the text, and everywhere with Hyphenated, which says that the text is one of names such as a list of classes.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Word, Suggestion, Index, Length and Entry, the pair of the dictionary.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Extension,

        [Parameter(Mandatory)]
        [string]$Kind,

        [switch]$Hyphenated
    )

    $dictionary = Get-SpellingDictionary
    foreach ($match in $dictionary.Pattern.Matches($Text))
    {
        $entry = $dictionary.Entry[$match.Value]
        if ($entry.ContainsKey('excludeExt') -and $Extension -in $entry['excludeExt'])
        {
            continue
        }

        $byKind = $false
        if ($entry.ContainsKey('scopeExt') -and $Extension -notin $entry['scopeExt'])
        {
            if ($Kind -notin $entry['scopeKindOtherExt'])
            {
                continue
            }
            $byKind = $true
        }

        $after = $match.Index + $match.Length
        if (($byKind -or $Hyphenated) -and
            (($match.Index -gt 0 -and $Text[$match.Index - 1] -eq '-') -or
            ($after -lt $Text.Length -and $Text[$after] -eq '-')))
        {
            continue
        }
        # A word in capitals is mostly the name of a file of the root
        if ($entry.ContainsKey('caseSensitiveOnly') -and $entry['caseSensitiveOnly'] -and
            $match.Value -ceq $match.Value.ToUpperInvariant())
        {
            continue
        }

        [pscustomobject]@{
            Word = $match.Value
            Suggestion = ConvertTo-SpellingCase -Original $match.Value -Replacement $entry['british']
            Index = $match.Index
            Length = $match.Length
            Entry = $entry
        }
    }
}

Export-ModuleMember -Function Get-SpellingDictionary, ConvertTo-SpellingCase, Find-SpellingWord
