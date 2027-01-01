# The link rules of the documentation check: the targets of the links of a document, their paths with the letter case and their anchors.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckFiles.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckMarkdown.psm1')
Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')

# A target holds round brackets only in pairs, and a title stands in quotation marks or round brackets, which a backslash escapes inside it
$script:Inline = [regex]::new(
    '\]\(\s*(<[^>]*>|(?:[^()\s]|\([^()\s]*\))*)(?:\s+(?:"(?:\\.|[^"\\])*"|''(?:\\.|[^''\\])*''|\((?:\\.|[^()\\])*\)))?\s*\)',
    'CultureInvariant')
$script:Html = [regex]::new(
    '<(?:a|img)\s[^>]*?(?<=\s)(?:href|src)\s*=\s*(?:"(?<Target>[^"]*)"|''(?<Target>[^'']*)''|(?<Target>[^\s"''=<>`]+))',
    'CultureInvariant, IgnoreCase')
# A definition can stand in a quote or behind a list marker, and five spaces behind a marker start code
$script:Definition = [regex]::new(
    "^(?: {0,3}(?:>[ \t]?|(?:[-*+]|[0-9]{1,9}[.)])(?: {1,4}|\t)(?![ \t])))* {0,3}$(Get-MarkdownDefinitionPattern)",
    'CultureInvariant')
$script:Placeholder = [regex]::new('^[A-Za-z][A-Za-z0-9_ -]*\z', 'CultureInvariant')
$script:Scheme = [regex]::new('^[A-Za-z][A-Za-z0-9+.-]*:', 'CultureInvariant')
$script:EntryOptions = [System.IO.EnumerationOptions]@{ AttributesToSkip = 0 }

function Get-DocsCheckLinkTarget
{
    <#
    .SYNOPSIS
    The raw link targets of a text line outside inline code: the reference definition first, then the inline links and the links and images in HTML.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    $targets = [System.Collections.Generic.List[string]]::new()
    if ($Line.IndexOfAny([char[]]']<') -ge 0)
    {
        $text = Hide-MarkdownCode -Line $Line
        $definition = $script:Definition.Match($text)
        if ($definition.Success)
        {
            $targets.Add($definition.Groups[1].Value)
        }
        foreach ($link in $script:Inline.Matches($text))
        {
            $targets.Add($link.Groups[1].Value)
        }
        foreach ($link in $script:Html.Matches($text))
        {
            $targets.Add($link.Groups['Target'].Value)
        }
    }

    return $targets.ToArray()
}

function Get-DocsCheckLink
{
    <#
    .SYNOPSIS
    The links of a parsed document outside the front matter and code blocks.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line and Target.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    for ($i = $Document.BodyStart; $i -lt $Document.Lines.Length; $i++)
    {
        if ($Document.Kind[$i] -ceq 'fence' -or $Document.Lines[$i].IndexOfAny([char[]]']<') -lt 0)
        {
            continue
        }
        foreach ($target in Get-DocsCheckLinkTarget -Line $Document.Lines[$i])
        {
            [pscustomobject]@{ Line = $i + 1; Target = $target }
        }
    }
}

function Join-DocsCheckPosixPath
{
    <#
    .SYNOPSIS
    Joins and normalises two relative POSIX paths: dots resolved, repeated slashes collapsed, a leading .. and a trailing slash kept.
    .DESCRIPTION
    An empty result is ., and ./ with a trailing slash.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Base,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Path
    )

    $joined = if ($Base -ceq '') { $Path } elseif ($Path -ceq '') { $Base } else { "$Base/$Path" }
    if ($joined -ceq '')
    {
        return '.'
    }

    $segments = [System.Collections.Generic.List[string]]::new()
    foreach ($segment in $joined.Split('/'))
    {
        if ($segment -ceq '' -or $segment -ceq '.')
        {
            continue
        }
        if ($segment -ceq '..' -and $segments.Count -gt 0 -and $segments[$segments.Count - 1] -cne '..')
        {
            $segments.RemoveAt($segments.Count - 1)
        }
        else
        {
            $segments.Add($segment)
        }
    }

    $trailing = $joined -cmatch '/\z'
    if ($segments.Count -eq 0)
    {
        return $(if ($trailing) { './' } else { '.' })
    }

    return ($segments -join '/') + $(if ($trailing) { '/' } else { '' })
}

function Resolve-DocsCheckTarget
{
    <#
    .SYNOPSIS
    Splits a raw link target of a document into its file and its anchor, or says that it is skipped.
    .DESCRIPTION
    A target with a scheme, an empty target, a placeholder such as <link> and the heading of a DocFX tab (#tab/<id>) are skipped.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Skip, File, Anchor and Raw, the target text.
    File is a root-relative path with forward slashes, or $null when the target leaves the repository.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$DocumentPath,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Target
    )

    $skipped = [pscustomobject]@{ Skip = $true; File = $null; Anchor = $null; Raw = $Target }
    $target = $Target.Trim()
    if ($target -cmatch '^<' -and $target -cmatch '>\z')
    {
        $target = $target.Substring(1, $target.Length - 2).Trim()
        if ($script:Placeholder.IsMatch($target))
        {
            return $skipped
        }
    }
    if ($target -ceq '' -or $script:Scheme.IsMatch($target) -or $target -cmatch '^#tab/')
    {
        return $skipped
    }

    $filePart = $target
    $anchor = $null
    $hash = $target.IndexOf('#', [System.StringComparison]::Ordinal)
    if ($hash -ge 0)
    {
        $filePart = $target.Substring(0, $hash)
        $anchor = $target.Substring($hash + 1)
        if ($anchor.Contains('%'))
        {
            $anchor = [System.Uri]::UnescapeDataString($anchor)
        }
    }
    $question = $filePart.IndexOf('?', [System.StringComparison]::Ordinal)
    if ($question -ge 0)
    {
        $filePart = $filePart.Substring(0, $question)
    }
    if ($filePart.Contains('%'))
    {
        $filePart = [System.Uri]::UnescapeDataString($filePart)
    }

    $separator = $DocumentPath.LastIndexOf('/', [System.StringComparison]::Ordinal)
    $directory = if ($separator -lt 0) { '.' } else { $DocumentPath.Substring(0, $separator) }
    $base = if ($filePart -cmatch '^/') { '' } else { $directory }
    $part = if ($filePart -ceq '') { $DocumentPath.Substring($separator + 1) } else { $filePart.TrimStart('/') }
    $joined = Join-DocsCheckPosixPath -Base $base -Path $part
    if ($joined -ceq '..' -or $joined -cmatch '^\.\./')
    {
        return [pscustomobject]@{ Skip = $false; File = $null; Anchor = $anchor; Raw = $target }
    }

    return [pscustomobject]@{
        Skip = $false
        File = $(if ($joined -ceq '.') { '' } else { $joined })
        Anchor = $anchor
        Raw = $target
    }
}

function Test-DocsCheckPathExact
{
    <#
    .SYNOPSIS
    Whether the root-relative path exists with exactly this letter case, also on a case-insensitive file system.
    .DESCRIPTION
    Cache keeps the names of the directories already listed, and the caller owns it for one run.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$RelativePath,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.Dictionary[string, System.Collections.Generic.HashSet[string]]]$Cache
    )

    $full = [System.IO.Path]::Combine($Root, $RelativePath)
    if (-not ([System.IO.File]::Exists($full) -or [System.IO.Directory]::Exists($full)))
    {
        return $false
    }

    $current = $Root
    foreach ($segment in $RelativePath.Split('/'))
    {
        if ($segment -ceq '' -or $segment -ceq '.')
        {
            continue
        }
        $names = $null
        if (-not $Cache.TryGetValue($current, [ref]$names))
        {
            $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            foreach ($entry in [System.IO.Directory]::EnumerateFileSystemEntries($current, '*', $script:EntryOptions))
            {
                $null = $names.Add([System.IO.Path]::GetFileName($entry))
            }
            $Cache[$current] = $names
        }
        if (-not $names.Contains($segment))
        {
            return $false
        }
        $current = [System.IO.Path]::Combine($current, $segment)
    }

    return $true
}

function New-DocsCheckTargetCache
{
    <#
    .SYNOPSIS
    An empty cache for Get-DocsCheckTargetProblem, which the caller keeps for one repository and one run.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Directories, the names in each folder already listed, and Anchors, those of each Markdown file already parsed.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param()

    return [pscustomobject]@{
        Directories = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.HashSet[string]]]::new(
            [System.StringComparer]::Ordinal)
        Anchors = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.HashSet[string]]]::new(
            [System.StringComparer]::Ordinal)
    }
}

function Get-DocsCheckTargetProblem
{
    <#
    .SYNOPSIS
    What is wrong with a target in a repository: outside, missing, which includes a wrong letter case, anchor, or an empty text for a good one.
    .DESCRIPTION
    An anchor is checked only in a Markdown file, which is parsed when the cache does not hold it.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        # A root-relative path that Join-DocsCheckPosixPath normalised
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$RelativePath,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$Anchor,

        [Parameter(Mandatory)]
        [pscustomobject]$TargetCache
    )

    if ($RelativePath -cmatch '^\.\.(?:/|\z)')
    {
        return 'outside'
    }
    $isThere = Test-DocsCheckPathExact -Root $Root -RelativePath $RelativePath -Cache $TargetCache.Directories
    if (-not $isThere)
    {
        return 'missing'
    }
    if (-not $Anchor -or $RelativePath -cnotmatch '\.md\z' -or
        -not [System.IO.File]::Exists([System.IO.Path]::Combine($Root, $RelativePath)))
    {
        return ''
    }
    if (-not $TargetCache.Anchors.ContainsKey($RelativePath))
    {
        $read = Read-DocsCheckFile -Root $Root -RelativePath $RelativePath
        $parsed = ConvertTo-DocsCheckDocument -Path $RelativePath -Text $read.Text -ByteCount $read.ByteCount
        $TargetCache.Anchors[$RelativePath] = $parsed.Anchors
    }

    return $TargetCache.Anchors[$RelativePath].Contains($Anchor.ToLowerInvariant()) ? '' : 'anchor'
}

function Get-DocsCheckLinkFinding
{
    <#
    .SYNOPSIS
    The link findings of the documents: a target that leaves the repository, a missing target, a wrong letter case and an anchor that does not exist.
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

    $findings = [System.Collections.Generic.List[object]]::new()
    $cache = New-DocsCheckTargetCache
    foreach ($doc in $Documents)
    {
        $cache.Anchors[$doc.Path] = $doc.Anchors
    }

    foreach ($doc in $Documents)
    {
        foreach ($link in Get-DocsCheckLink -Document $doc)
        {
            $resolved = Resolve-DocsCheckTarget -DocumentPath $doc.Path -Target $link.Target
            if ($resolved.Skip)
            {
                continue
            }
            $question = @{
                Root = $Root
                # A target that leaves the repository has no file
                RelativePath = $resolved.File ?? '..'
                Anchor = $resolved.Anchor
                TargetCache = $cache
            }
            $message = switch (Get-DocsCheckTargetProblem @question)
            {
                'outside' { "link `"$($resolved.Raw)`" leaves the repository" }
                'missing' { "link target `"$($resolved.Raw)`" does not exist (the letter case counts)" }
                'anchor' { "anchor `"#$($resolved.Anchor)`" not found in $($resolved.File)" }
            }
            if ($message)
            {
                $finding = @{ Path = $doc.Path; LineNumber = $link.Line; Rule = 'links'; Message = $message }
                $findings.Add((New-DocsCheckFinding @finding))
            }
        }
    }

    return $findings.ToArray()
}

Export-ModuleMember -Function Get-DocsCheckLinkTarget, Get-DocsCheckLink, Join-DocsCheckPosixPath,
Resolve-DocsCheckTarget, Test-DocsCheckPathExact, New-DocsCheckTargetCache, Get-DocsCheckTargetProblem,
Get-DocsCheckLinkFinding
