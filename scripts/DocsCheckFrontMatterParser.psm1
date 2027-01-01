# The reading of the front matter of a document, and which of the documents is a record.
# docs/000-handbook/030-documentation.md owns the rules of the front matter.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:KeyLine = [regex]::new('^([A-Za-z_][A-Za-z0-9_-]*):(?:\s+([^\r\n\u2028\u2029]*?))?\s*\z', 'CultureInvariant')
$script:Quoted = [regex]::new('^(["''])([^\r\n\u2028\u2029]*)\1\z', 'CultureInvariant')
# A quote inside is doubled in single quotes, and in double quotes a backslash stands only before what YAML knows as an escape
$script:QuotedScalar = [regex]::new(
    '^(?:''(?:[^'']|'''')*''|"(?:[^"\\]|\\(?:[0abt\tnvfre "/\\N_LP]|x[0-9A-Fa-f]{2}|u[0-9A-Fa-f]{4}|U[0-9A-Fa-f]{8}))*")\z',
    'CultureInvariant')
$script:Escape = [regex]::new('\\(["\\])', 'CultureInvariant')
# An item of a list: a comma inside its quotes belongs to it
$script:ListItem = [regex]::new('(?<=^|,)\s*(?:"(?:[^"\\]|\\.)*"|''(?:[^'']|'''')*'')?[^,]*', 'CultureInvariant')
$script:ScalarBreak = [regex]::new(': |:$| #', 'CultureInvariant')
$script:ScalarIndicator = [regex]::new('^(?:[?:,\[\]{}#&*!|>''"%@`]|-(?!\S))', 'CultureInvariant')
$script:ListBreak = [regex]::new('[\[\]{}]', 'CultureInvariant')

function Remove-DocsCheckQuote
{
    <#
    .SYNOPSIS
    The text of a value without its pair of surrounding quotes and without the escapes that they need:
    a doubled quote inside single quotes, and a backslash before a quote or a backslash inside double quotes.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $match = $script:Quoted.Match($Text)
    if (-not $match.Success)
    {
        return $Text
    }
    if ($match.Groups[1].Value -ceq "'")
    {
        return $match.Groups[2].Value.Replace("''", "'")
    }

    return $script:Escape.Replace($match.Groups[2].Value, '$1')
}

function Test-DocsCheckYamlScalar
{
    <#
    .SYNOPSIS
    Whether a YAML parser such as the one of VS Code reads the text as a plain or quoted scalar.
    .DESCRIPTION
    A plain scalar ends at ": " or " #" and must not start with an indicator, which a hyphen is only in front of a space.
    In a list it also ends at a bracket or a brace.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [switch]$IsListItem
    )

    if ($Text -ceq '' -or $script:QuotedScalar.IsMatch($Text))
    {
        return $true
    }

    return -not $script:ScalarBreak.IsMatch($Text) -and -not $script:ScalarIndicator.IsMatch($Text) -and
    -not ($IsListItem -and $script:ListBreak.IsMatch($Text))
}

function Read-DocsCheckFrontMatter
{
    <#
    .SYNOPSIS
    Parses the simple YAML subset of the front matter of a document: key: value and inline lists.
    .DESCRIPTION
    A key that repeats keeps its first position and its last value.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Entries, an ordinal dictionary from the key to its Value, Items, IsList, Raw and Line, and Problems, the lines that cannot be read, each with Line and Message.
    A list value has IsList set and its items in Items, and a scalar has IsList unset and its text in Value.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $entries = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    $problems = [System.Collections.Generic.List[object]]::new()
    for ($i = 1; $i -lt $Document.FrontMatterEnd; $i++)
    {
        $text = $Document.Lines[$i]
        $trimmed = $text.Trim()
        if ($trimmed -ceq '' -or $trimmed -cmatch '^#')
        {
            continue
        }
        $match = $script:KeyLine.Match($text)
        if (-not $match.Success)
        {
            $problems.Add([pscustomobject]@{ Line = $i + 1; Message = "unsupported front matter line `"$trimmed`"" })
            continue
        }

        $key = $match.Groups[1].Value
        $raw = $match.Groups[2].Value
        $isList = $raw -cmatch '^\[' -and $raw -cmatch '\]\z'
        $value = $null
        $items = [string[]]@()
        if ($isList)
        {
            $inner = $raw.Substring(1, $raw.Length - 2).Trim()
            $listed = if ($inner -ceq '') { @() }
            else { @(foreach ($element in $script:ListItem.Matches($inner)) { $element.Value.Trim() }) }
            foreach ($item in $listed)
            {
                if (-not (Test-DocsCheckYamlScalar -Text $item -IsListItem))
                {
                    $problems.Add([pscustomobject]@{ Line = $i + 1; Message = "the list item `"$item`" of `"$key`" is no valid YAML scalar. Rephrase it" })
                }
            }
            $items = [string[]]@(foreach ($item in $listed) { Remove-DocsCheckQuote -Text $item })
        }
        else
        {
            if (-not (Test-DocsCheckYamlScalar -Text $raw))
            {
                $template = 'the value of "{0}" is no valid YAML scalar, because it holds ": " or " #", starts with a YAML indicator or has a quote inside its quotes that is not escaped. Rephrase it'
                $problems.Add([pscustomobject]@{ Line = $i + 1; Message = ($template -f $key) })
            }
            $value = Remove-DocsCheckQuote -Text $raw
        }
        if ($entries.Contains($key))
        {
            $problems.Add([pscustomobject]@{ Line = $i + 1; Message = "duplicate key `"$key`"" })
        }
        $entries[$key] = [pscustomobject]@{ Value = $value; Items = $items; IsList = $isList; Raw = $raw; Line = $i + 1 }
    }

    return [pscustomobject]@{ Entries = $entries; Problems = $problems.ToArray() }
}

function Get-DocsCheckFrontMatter
{
    <#
    .SYNOPSIS
    The parsed front matter of a document, or $null when it has none that is closed.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Entries and Problems, as Read-DocsCheckFrontMatter returns them.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    if ($Document.FrontMatterEnd -gt 0)
    {
        return Read-DocsCheckFrontMatter -Document $Document
    }

    return $null
}

function Test-DocsCheckRecord
{
    <#
    .SYNOPSIS
    Whether a document is a record, which is a document of the type history in a folder of documents: it stays as it was written.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    if ($Document.FrontMatterEnd -le 0 -or $Document.Folder -ceq '')
    {
        return $false
    }

    $entries = (Read-DocsCheckFrontMatter -Document $Document).Entries

    return $entries.Contains('type') -and -not $entries['type'].IsList -and $entries['type'].Value -ceq 'history'
}

Export-ModuleMember -Function Read-DocsCheckFrontMatter, Get-DocsCheckFrontMatter, Test-DocsCheckRecord
