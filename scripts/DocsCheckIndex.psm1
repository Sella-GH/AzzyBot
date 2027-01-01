# The index rule of the documentation check: docs/README.md holds a generated list of every document between two markers, those under docs/ and those of the further folders.
# docs/000-handbook/030-documentation.md owns the rule.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFrontMatterParser.psm1')

$script:IndexPath = 'docs/README.md'
$script:Start = '<!-- docs-index:start -->'
$script:End = '<!-- docs-index:end -->'
$script:Command = 'pwsh scripts/Test-Documentation.ps1 -WriteIndex'
$script:Templates = 'docs/900-templates/'
$script:Number = [regex]::new('^[0-9]+-', 'CultureInvariant')
$script:Placeholder = [regex]::new('^<.*>\z', 'CultureInvariant')
$script:RowTarget = [regex]::new('^\| \[.*?\]\(([^)\s]*)\)', 'CultureInvariant')
$script:LineEnd = [regex]::new('(\r\n|\n)', 'CultureInvariant')
$script:BlockScalar = [regex]::new('^[>|][-+]?\z', 'CultureInvariant')
$script:Shown = 3

function ConvertTo-DocsCheckIndexTitle
{
    <#
    .SYNOPSIS
    The title that a folder or file name reads as: without its number, hyphens as spaces and the first letter upper case.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    $words = $script:Number.Replace($Name, '').Replace('-', ' ')
    if ($words -ceq '')
    {
        return $Name
    }

    return $words.Substring(0, 1).ToUpperInvariant() + $words.Substring(1)
}

function Get-DocsCheckIndexEntry
{
    <#
    .SYNOPSIS
    What the index says about a document, as Folder, Path, Title, Summary and Status, or $null for a document that it does not list.
    .DESCRIPTION
    A document is listed when it lies in a folder of docs/ or in a further folder of documents, and its front matter has a title, a type and a summary.
    Path is relative to docs/, and Folder is the folder of docs/, or the path from docs/ to the further folder.
    A template holds placeholders, so its title is its heading or, when that is one too, its file name, and its summary says that it is a template.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $segments = $Document.Path.Split('/')
    $further = $Document.Folder -cne 'docs'
    if ($Document.Folder -ceq '' -or (-not $further -and $segments.Length -lt 3))
    {
        return
    }
    $frontMatter = Get-DocsCheckFrontMatter -Document $Document
    if ($null -eq $frontMatter)
    {
        return
    }

    $value = @{}
    foreach ($key in 'title', 'type', 'summary', 'status')
    {
        $entry = $frontMatter.Entries[$key]
        $value[$key] = if ($null -eq $entry -or $entry.IsList -or $script:BlockScalar.IsMatch($entry.Value)) { '' }
        else { $entry.Value.Trim() }
    }
    if ($value.title -ceq '' -or $value.type -ceq '' -or $value.summary -ceq '')
    {
        return
    }

    $title = $value.title
    $summary = $value.summary
    if ($Document.Path -cmatch "^$([regex]::Escape($script:Templates))")
    {
        $name = ConvertTo-DocsCheckIndexTitle -Name ([System.IO.Path]::GetFileNameWithoutExtension(
                $segments[$segments.Length - 1]))
        if ($script:Placeholder.IsMatch($title))
        {
            $heading = $Document.Headings | Where-Object { $_.Level -eq 1 } | Select-Object -First 1
            $title = if ($null -eq $heading -or $script:Placeholder.IsMatch($heading.Text)) { $name }
            else { $heading.Text }
        }
        if ($script:Placeholder.IsMatch($summary))
        {
            $summary = "Template for a new $($name.ToLowerInvariant()) page."
        }
    }

    return [pscustomobject]@{
        Folder = $further ? "../$($Document.Folder)" : $segments[1]
        Path = $further ? "../$($Document.Path)" : $Document.Path.Substring(5)
        Title = $title
        Summary = $summary
        Status = $value.status
    }
}

function Get-DocsCheckIndexText
{
    <#
    .SYNOPSIS
    The generated part of the index, its lines joined with LF, and an empty string when there is nothing to list.
    .DESCRIPTION
    One heading and table per folder of docs/, in ordinal order of the folders, then per further folder, and the rows in ordinal order of the path.
    In 300-guides, site and a further folder the pages without a number come after the numbered ones, in the order of their titles.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$Documents
    )

    # The value of each folder is a sorted dictionary of its entries
    $groups = [System.Collections.Generic.SortedDictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($doc in $Documents)
    {
        $entry = Get-DocsCheckIndexEntry -Document $doc
        if ($null -eq $entry)
        {
            continue
        }
        $further = $entry.Folder -cmatch '^\.\./'
        # U+0001 puts the folders of docs/ first, U+0002 the further ones behind them
        $group = "$($further ? [char]2 : [char]1)$($entry.Folder)"
        if (-not $groups.ContainsKey($group))
        {
            $groups[$group] = [System.Collections.Generic.SortedDictionary[string, object]]::new(
                [System.StringComparer]::Ordinal)
        }
        $byTitle = ($further -or $entry.Folder -ceq '300-guides' -or $entry.Folder -ceq 'site') -and
        -not $script:Number.IsMatch(
            $entry.Path.Substring($entry.Path.LastIndexOf('/', [System.StringComparison]::Ordinal) + 1))
        # U+0001 and U+0002 put the numbered pages first and end the title before the path
        $key = if ($byTitle) { "$([char]2)$($entry.Title.ToUpperInvariant())$([char]1)$($entry.Path)" } else { "$([char]1)$($entry.Path)" }
        $groups[$group][$key] = $entry
    }

    $blocks = foreach ($group in $groups.Keys)
    {
        $folder = $group.Substring($group.LastIndexOf('/', [System.StringComparison]::Ordinal) + 1).TrimStart([char]1)
        $rows = foreach ($entry in $groups[$group].Values)
        {
            # A percent sign goes first, because the others add one
            $target = $entry.Path.Replace('%', '%25').Replace('#', '%23').Replace(' ', '%20').
            Replace('(', '%28').Replace(')', '%29')
            $suffix = if ($entry.Status -cin 'deprecated', 'superseded', 'draft') { " ($($entry.Status))" } else { '' }
            "| [$($entry.Title.Replace('|', '\|'))]($target)$suffix | $($entry.Summary.Replace('|', '\|')) |"
        }
        (@("## $(ConvertTo-DocsCheckIndexTitle -Name $folder)", '', '| Document | Summary |', '|---|---|') +
        @($rows)) -join "`n"
    }

    return @($blocks) -join "`n`n"
}

function Find-DocsCheckIndexMarker
{
    <#
    .SYNOPSIS
    The indexes of the two marker lines outside fences, as Start and End, or $null when one is missing or the end is not after the start.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $start = -1
    $end = -1
    for ($i = $Document.BodyStart; $i -lt $Document.Lines.Length; $i++)
    {
        if ($Document.Kind[$i] -ceq 'fence')
        {
            continue
        }
        $text = $Document.Lines[$i].TrimEnd()
        if ($start -lt 0 -and $text -ceq $script:Start)
        {
            $start = $i
        }
        elseif ($end -lt 0 -and $text -ceq $script:End)
        {
            $end = $i
        }
    }
    if ($start -lt 0 -or $end -le $start)
    {
        return
    }

    return [pscustomobject]@{ Start = $start; End = $end }
}

function Measure-DocsCheckIndexBlock
{
    <#
    .SYNOPSIS
    The number of bytes between the marker lines of docs/README.md, and 0 for any other document or an index without them.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $marker = if ($Document.Path -ceq $script:IndexPath) { Find-DocsCheckIndexMarker -Document $Document }
    if ($null -eq $marker -or $marker.End - $marker.Start -lt 2)
    {
        return 0
    }

    $lines = [string[]]$Document.Lines[($marker.Start + 1)..($marker.End - 1)]

    return [System.Text.Encoding]::UTF8.GetByteCount([string]::Join("`n", $lines)) + 1
}

function Get-DocsCheckIndexDifference
{
    <#
    .SYNOPSIS
    A short account of how the rows of the index differ from the generated ones: the first missing, changed and surplus documents.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Current,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Expected
    )

    $have = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    foreach ($line in $Current)
    {
        $match = $script:RowTarget.Match($line)
        if ($match.Success)
        {
            $have[$match.Groups[1].Value] = $line
        }
    }
    $want = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    foreach ($line in $Expected.Split("`n"))
    {
        $match = $script:RowTarget.Match($line)
        if ($match.Success)
        {
            $want[$match.Groups[1].Value] = $line
        }
    }

    $parts = foreach ($group in @(
            @{ Name = 'missing'; Path = @($want.Keys | Where-Object { -not $have.Contains($_) }) }
            @{
                Name = 'changed'
                Path = @($want.Keys | Where-Object {
                        $have.Contains($_) -and -not [string]::Equals($have[$_], $want[$_])
                    })
            }
            @{ Name = 'no longer listed'; Path = @($have.Keys | Where-Object { -not $want.Contains($_) }) }))
    {
        if ($group.Path.Count -gt 0)
        {
            $more = if ($group.Path.Count -gt $script:Shown) { " and $($group.Path.Count - $script:Shown) more" } else { '' }
            "$($group.Name): $(@($group.Path | Select-Object -First $script:Shown) -join ', ')$more"
        }
    }
    if (-not $parts)
    {
        return 'the headings, the order or the blank lines differ'
    }

    return @($parts) -join ', '
}

function Get-DocsCheckIndexFinding
{
    <#
    .SYNOPSIS
    The index findings: docs/README.md missing while there are documents, a marker missing or in the wrong order, and a generated part that is out of date.
    .DESCRIPTION
    An index that the configuration excludes is not among the documents and is not checked.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, Line, Rule and Message.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$Documents,

        [Parameter(Mandatory)]
        [string]$Root
    )

    $index = $Documents | Where-Object { $_.Path -ceq $script:IndexPath } | Select-Object -First 1
    if ($null -eq $index)
    {
        $pages = @($Documents | Where-Object { $_.Folder -cne '' })
        if ($pages.Count -gt 0 -and -not [System.IO.File]::Exists([System.IO.Path]::Combine($Root, $script:IndexPath)))
        {
            New-DocsCheckFinding -Path $script:IndexPath -LineNumber 1 -Rule 'index' -Message "$script:IndexPath is missing"
        }
        return
    }

    $marker = Find-DocsCheckIndexMarker -Document $index
    if ($null -eq $marker)
    {
        New-DocsCheckFinding -Path $script:IndexPath -LineNumber 1 -Rule 'index' -Message "the index needs the lines $script:Start and $script:End, each on its own line and in that order"
        return
    }

    $current = [string[]]@(for ($i = $marker.Start + 1; $i -lt $marker.End; $i++) { $index.Lines[$i] })
    $expected = Get-DocsCheckIndexText -Documents $Documents
    $wanted = [string[]]@(if ($expected -cne '') { $expected.Split("`n") })
    # Character by character, because -cne takes a letter and its composed form for the same
    if (-not [string]::Equals(($current -join "`n"), ($wanted -join "`n")) -or $current.Count -ne $wanted.Count)
    {
        $difference = Get-DocsCheckIndexDifference -Current $current -Expected $expected
        New-DocsCheckFinding -Path $script:IndexPath -LineNumber ($marker.Start + 1) -Rule 'index' -Message "the index is out of date, run $script:Command ($difference)"
    }
}

function Write-DocsCheckIndex
{
    <#
    .SYNOPSIS
    Writes the generated part of docs/README.md with the line endings of the file, and returns whether the file changed.
    .DESCRIPTION
    Throws when the file is missing or excluded, or a marker is missing.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$Documents
    )

    $index = $Documents | Where-Object { $_.Path -ceq $script:IndexPath } | Select-Object -First 1
    if ($null -eq $index)
    {
        throw "$script:IndexPath does not exist or is excluded"
    }
    $marker = Find-DocsCheckIndexMarker -Document $index
    if ($null -eq $marker)
    {
        throw "$script:IndexPath needs the lines $script:Start and $script:End, each on its own line and in that order"
    }

    $full = [System.IO.Path]::Combine($Root, $script:IndexPath)
    # The byte order mark stays a character of the first line, so that it is written back
    $old = [System.Text.Encoding]::UTF8.GetString([System.IO.File]::ReadAllBytes($full))
    # The lines at the even positions and their endings between them
    $pieces = $script:LineEnd.Split($old)
    $ending = if ($old.Contains("`r`n")) { "`r`n" } else { "`n" }
    $expected = Get-DocsCheckIndexText -Documents $Documents
    $block = if ($expected -ceq '') { '' } else { $expected.Replace("`n", $ending) + $ending }
    $head = [string]::Concat([string[]]$pieces[0..(2 * $marker.Start + 1)])
    $tail = [string]::Concat([string[]]$pieces[(2 * $marker.End)..($pieces.Length - 1)])
    $new = "$head$block$tail"
    if ([string]::Equals($new, $old))
    {
        return $false
    }

    [System.IO.File]::WriteAllBytes($full, [System.Text.UTF8Encoding]::new($false).GetBytes($new))
    return $true
}

Export-ModuleMember -Function Measure-DocsCheckIndexBlock, Get-DocsCheckIndexText, Get-DocsCheckIndexFinding,
Write-DocsCheckIndex
