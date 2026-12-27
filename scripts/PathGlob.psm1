# Glob matching of the paths that a check reads, with / as the separator on every platform.
# -like and System.IO.Enumeration.FileSystemName let * span a slash and know no **, so neither fits.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function ConvertTo-GlobPattern
{
    <#
    .SYNOPSIS
    The regular expression of one glob.
    .DESCRIPTION
    A segment ** is any number of directories, * any run of characters except /, ? one such character, and every other character stands for itself.
    A wildcard does not match the dot that starts a segment, so a dot segment is matched only by a glob segment that starts with a dot as well, unless DotSegment is set.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Glob,

        [switch]$DotSegment
    )

    $noDot = if ($DotSegment) { '' } else { '(?!\.)' }

    $segments = $Glob.Split('/')
    $pattern = [System.Text.StringBuilder]::new('^')
    for ($i = 0; $i -lt $segments.Count; $i++)
    {
        $segment = $segments[$i]
        $last = $i -eq $segments.Count - 1
        if ($segment -ceq '**')
        {
            $null = $pattern.Append($(if ($last) { "(?:$noDot[^/]*(?:/$noDot[^/]*)*)?" } else { "(?:$noDot[^/]*/)*" }))
            continue
        }

        if ($segment -cnotmatch '^\.')
        {
            $null = $pattern.Append($noDot)
        }
        foreach ($character in $segment.ToCharArray())
        {
            $null = $pattern.Append($(switch ($character)
                    {
                        '*' { '[^/]*' }
                        '?' { '[^/]' }
                        default { [regex]::Escape([string]$character) }
                    }))
        }
        if (-not $last)
        {
            $null = $pattern.Append('/')
        }
    }

    return $pattern.Append('\z').ToString()
}

function New-PathGlobMatcher
{
    <#
    .SYNOPSIS
    A matcher of the globs for Test-PathGlob: a path matches when one glob matches the whole path.
    .PARAMETER DotSegment
    Lets a wildcard match a segment that starts with a dot.
    #>
    [OutputType([regex[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Globs,

        [switch]$DotSegment
    )

    return [regex[]]@(foreach ($glob in $Globs)
        {
            [regex]::new((ConvertTo-GlobPattern -Glob $glob -DotSegment:$DotSegment),
                [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
        })
}

function Test-PathGlob
{
    <#
    .SYNOPSIS
    True when a glob of the matcher matches the whole path, letter case included.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [regex[]]$Matcher,

        [Parameter(Mandatory)]
        [string]$Path
    )

    foreach ($regex in $Matcher)
    {
        if ($regex.IsMatch($Path))
        {
            return $true
        }
    }
    return $false
}

Export-ModuleMember -Function New-PathGlobMatcher, Test-PathGlob
