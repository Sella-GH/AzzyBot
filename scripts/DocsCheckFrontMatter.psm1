# The front matter rules of the documentation check: the keys, the values and the title of each document under docs/, with the DocFX keys and includes of docs/site/.
# docs/000-handbook/030-documentation.md owns the rules.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFrontMatterParser.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckLinks.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckMarkdown.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckSentence.psm1')

$script:Required = @('title', 'type', 'summary', 'audience', 'last_reviewed', 'status')
$script:Optional = @('covers', 'superseded_by')
$script:Types = @('index', 'guide', 'runbook', 'reference', 'architecture', 'rules', 'knowledge', 'history')
$script:Statuses = @('current', 'draft', 'deprecated', 'superseded')
$script:Audiences = @('[agent]', '[human]', '[agent, human]')
$script:MaximumSummary = 200
$script:Site = 'docs/site/'
$script:Include = [regex]::new('^\[!INCLUDE\s*\[[^\]]*\]\(([^)\s]+)\)\]\s*\z', 'CultureInvariant')

$script:Date = [regex]::new('^([0-9]{4})-([0-9]{2})-([0-9]{2})\z', 'CultureInvariant')
$script:BlockScalar = [regex]::new('^[>|][-+]?\z', 'CultureInvariant')

function Test-DocsCheckSiteKey
{
    <#
    .SYNOPSIS
    Whether a front matter key is one that DocFX reads from a page of docs/site/: uid and the keys that start with an underscore, such as _layout.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Key
    )

    return $Path -cmatch "^$([regex]::Escape($script:Site))" -and ($Key -ceq 'uid' -or $Key -cmatch '^_')
}

function Get-DocsCheckTitleHeading
{
    <#
    .SYNOPSIS
    The first # heading of a document, or for a page of docs/site/ without one the first # heading of the file that its first [!INCLUDE [..](path)] line outside a fence names, or $null.
    .DESCRIPTION
    A DocFX page that includes a file, such as the home page that shows the package readme, takes its heading from that file.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [System.Collections.Generic.Dictionary[string, object]]$ByPath
    )

    $own = $Document.Headings | Where-Object { $_.Level -eq 1 } | Select-Object -First 1
    if ($null -ne $own -or $Document.Path -cnotmatch "^$([regex]::Escape($script:Site))")
    {
        return $own
    }

    for ($i = $Document.BodyStart; $i -lt $Document.Lines.Length; $i++)
    {
        $match = if ($Document.Kind[$i] -ceq 'fence') { $null } else { $script:Include.Match($Document.Lines[$i].Trim()) }
        if ($null -eq $match -or -not $match.Success)
        {
            continue
        }
        $file = (Resolve-DocsCheckTarget -DocumentPath $Document.Path -Target $match.Groups[1].Value).File
        $included = $null
        if ($null -eq $file -or -not $ByPath.TryGetValue($file, [ref]$included))
        {
            return $null
        }
        return $included.Headings | Where-Object { $_.Level -eq 1 } | Select-Object -First 1
    }

    return $null
}

function Test-DocsCheckRealDate
{
    <#
    .SYNOPSIS
    Whether the text is a calendar date as YYYY-MM-DD with a year from 0100.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $match = $script:Date.Match($Text)
    if (-not $match.Success -or [int]$match.Groups[1].Value -lt 100)
    {
        return $false
    }

    $parsed = [datetime]::MinValue
    return [datetime]::TryParseExact(
        $Text, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$parsed)
}

function Add-DocsCheckFrontMatterFinding
{
    <#
    .SYNOPSIS
    Adds a front-matter finding of a document to the list.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$Found,

        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [int]$LineNumber,

        [Parameter(Mandatory)]
        [string]$Message
    )

    $Found.Add((New-DocsCheckFinding -Path $Document.Path -LineNumber $LineNumber -Rule 'front-matter' -Message $Message))
}

function Get-DocsCheckEntryText
{
    <#
    .SYNOPSIS
    The text of a front matter value as a message shows it, and a list as the document writes it.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$FrontMatterEntry
    )

    if ($FrontMatterEntry.IsList)
    {
        return $FrontMatterEntry.Raw
    }

    return $FrontMatterEntry.Value
}

function Get-DocsCheckSupersededProblem
{
    <#
    .SYNOPSIS
    The problems of status superseded and the key superseded_by, as objects with Line and Message.
    .DESCRIPTION
    The key is required with the status superseded and forbidden with any other.
    Its value is the path of an existing file from the repository root, with exactly its letter case.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$FrontMatter,

        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.Dictionary[string, System.Collections.Generic.HashSet[string]]]$Cache
    )

    $superseded = $FrontMatter.Contains('status') -and -not $FrontMatter['status'].IsList -and
    $FrontMatter['status'].Value -ceq 'superseded'
    if (-not $FrontMatter.Contains('superseded_by'))
    {
        if ($superseded)
        {
            [pscustomobject]@{ Line = $FrontMatter['status'].Line; Message = 'status superseded needs the key superseded_by' }
        }
        return
    }

    $by = $FrontMatter['superseded_by']
    if (-not $superseded)
    {
        [pscustomobject]@{ Line = $by.Line; Message = 'superseded_by is allowed only with the status superseded' }
        return
    }

    $path = "$($by.Value)"
    if ($by.IsList -or $path -ceq '' -or $path -cmatch '^/' -or
        -not (Test-DocsCheckPathExact -Root $Root -RelativePath $path -Cache $Cache) -or
        -not [System.IO.File]::Exists([System.IO.Path]::Combine($Root, $path)))
    {
        [pscustomobject]@{ Line = $by.Line; Message = "superseded_by `"$($by.Raw)`" is not the path of a file from the repository root (the letter case counts)" }
    }
}

function Get-DocsCheckFrontMatterFinding
{
    <#
    .SYNOPSIS
    The front matter findings of the documents.
    .DESCRIPTION
    A document in the root must have none.
    A document under docs/ needs the six required keys, and only the templates may hold placeholders.
    A page of docs/site/ may also carry the DocFX keys, and without a # heading of its own it takes the one of its first include.
    Root is the repository, where superseded_by is looked up.
    Today is the date as yyyy-MM-dd that last_reviewed must not exceed.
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
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Today
    )

    $directoryCache = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.HashSet[string]]]::new(
        [System.StringComparer]::Ordinal)
    $findings = [System.Collections.Generic.List[object]]::new()
    $byPath = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($doc in $Documents)
    {
        $byPath[$doc.Path] = $doc
    }
    foreach ($doc in $Documents)
    {
        if (-not $doc.Path.Contains('/'))
        {
            if ($doc.HasFrontMatter)
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber 1 -Message "$($doc.Path) must not have front matter"
            }
            continue
        }
        if ($doc.Folder -ceq '')
        {
            continue
        }

        if (-not $doc.HasFrontMatter)
        {
            Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber 1 -Message 'missing front matter (the file must start with "---")'
            continue
        }
        if ($doc.FrontMatterEnd -lt 0)
        {
            Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber 1 -Message 'front matter is not closed with "---"'
            continue
        }

        $parsed = Read-DocsCheckFrontMatter -Document $doc
        $entries = $parsed.Entries
        foreach ($problem in $parsed.Problems)
        {
            $problemFinding = @{
                Found = $findings
                Document = $doc
                LineNumber = $problem.Line
                Message = $problem.Message
            }
            Add-DocsCheckFrontMatterFinding @problemFinding
        }

        foreach ($key in $script:Required)
        {
            if (-not $entries.Contains($key))
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber 1 -Message "missing required key `"$key`""
            }
        }
        if ($doc.Path -cmatch '^docs/900-templates/')
        {
            continue
        }

        foreach ($key in $entries.Keys)
        {
            if ($script:Required -cnotcontains $key -and $script:Optional -cnotcontains $key -and
                -not (Test-DocsCheckSiteKey -Path $doc.Path -Key $key))
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $entries[$key].Line -Message "unknown key `"$key`""
            }
        }

        if ($entries.Contains('type'))
        {
            $type = $entries['type']
            if ($type.IsList -or $script:Types -cnotcontains $type.Value)
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $type.Line -Message "type `"$($type.Raw)`" is not one of $($script:Types -join ', ')"
            }
        }

        if ($entries.Contains('status'))
        {
            $status = $entries['status']
            if ($status.IsList -or $script:Statuses -cnotcontains $status.Value)
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $status.Line -Message "status `"$($status.Raw)`" is not one of $($script:Statuses -join ', ')"
            }
        }

        foreach ($problem in Get-DocsCheckSupersededProblem -FrontMatter $entries -Root $Root -Cache $directoryCache)
        {
            $problemFinding = @{
                Found = $findings
                Document = $doc
                LineNumber = $problem.Line
                Message = $problem.Message
            }
            Add-DocsCheckFrontMatterFinding @problemFinding
        }

        if ($entries.Contains('covers') -and -not $entries['covers'].IsList)
        {
            Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $entries['covers'].Line -Message 'covers must be a list, such as [src/**, scripts/*.ps1]'
        }

        if ($entries.Contains('audience'))
        {
            $audience = $entries['audience']
            $text = if ($audience.IsList) { "[$($audience.Items -join ', ')]" } else { '' }
            if ($script:Audiences -cnotcontains $text)
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $audience.Line -Message "audience `"$($audience.Raw)`" must be [agent], [human] or [agent, human]"
            }
        }

        if ($entries.Contains('last_reviewed'))
        {
            $reviewed = $entries['last_reviewed']
            if ($reviewed.IsList -or -not (Test-DocsCheckRealDate -Text $reviewed.Value))
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $reviewed.Line -Message "last_reviewed `"$($reviewed.Raw)`" is not a real date (YYYY-MM-DD)"
            }
            elseif ([string]::CompareOrdinal($reviewed.Value, $Today) -gt 0)
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $reviewed.Line -Message "last_reviewed $($reviewed.Value) is after today ($Today)"
            }
        }

        if ($entries.Contains('summary'))
        {
            $summary = $entries['summary']
            if ($summary.IsList -or $summary.Value -ceq '' -or $script:BlockScalar.IsMatch($summary.Value))
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $summary.Line -Message 'summary must be one non-empty line'
            }
            elseif ((Split-DocsCheckSentence -Line $summary.Value).Parts.Count -gt 1)
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $summary.Line -Message 'summary must be one sentence'
            }
            elseif ($summary.Value.Length -gt $script:MaximumSummary)
            {
                $length = Measure-DocsCheckCharacter -Text $summary.Value
                if ($length -gt $script:MaximumSummary)
                {
                    Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $summary.Line -Message "summary has $length characters, the limit is $script:MaximumSummary"
                }
            }
        }

        if ($entries.Contains('title'))
        {
            $title = $entries['title']
            $heading = Get-DocsCheckTitleHeading -Document $doc -ByPath $byPath
            if ($null -eq $heading)
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $title.Line -Message 'the document has no "# " heading to match the title'
            }
            elseif ($title.IsList -or $title.Value -cne $heading.Text)
            {
                Add-DocsCheckFrontMatterFinding -Found $findings -Document $doc -LineNumber $title.Line -Message "title `"$(Get-DocsCheckEntryText -FrontMatterEntry $title)`" differs from the heading `"$($heading.Text)`" (line $($heading.Line))"
            }
        }
    }

    return $findings.ToArray()
}

Export-ModuleMember -Function Get-DocsCheckFrontMatterFinding
