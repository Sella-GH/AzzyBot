# The covers rule of the documentation check: each path or glob in the covers list of a page matches a file, because a moved or renamed one otherwise ends the reviews of the page without a sign.
# docs/000-handbook/030-documentation.md owns the rule.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFrontMatterParser.psm1')
Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')

# A general page, whose number ends in 0, also names files that only some projects have, and a template holds placeholders
$script:Skipped = [regex]::new('^docs/(?:[0-9]{3}-[^/]+/[0-9]{2}0-|900-templates/)', 'CultureInvariant')

function Test-DocsCheckCoversMatch
{
    <#
    .SYNOPSIS
    Whether a path or glob matches one of the files, as the coverage check of a pull request matches it.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Glob,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Files
    )

    $matcher = [regex[]]@(New-PathGlobMatcher -Globs $Glob -DotSegment)
    foreach ($file in $Files)
    {
        # Called directly, because a function call for each file of a large repository takes seconds
        if ($matcher[0].IsMatch($file))
        {
            return $true
        }
    }

    return $false
}

function Get-DocsCheckCoversFinding
{
    <#
    .SYNOPSIS
    The entries of the covers lists that match none of the files.
    .DESCRIPTION
    Files are the root-relative paths of the repository.
    A page whose number ends in 0, a template and a record are left out.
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
        [AllowEmptyCollection()]
        [string[]]$Files
    )

    foreach ($doc in $Documents)
    {
        if ($doc.Folder -ceq '' -or $script:Skipped.IsMatch($doc.Path) -or (Test-DocsCheckRecord -Document $doc))
        {
            continue
        }
        $frontMatter = Get-DocsCheckFrontMatter -Document $doc
        $covers = if ($null -ne $frontMatter) { $frontMatter.Entries['covers'] }
        if ($null -eq $covers -or -not $covers.IsList)
        {
            continue
        }
        foreach ($glob in $covers.Items | Where-Object { $_ -and -not (Test-DocsCheckCoversMatch -Glob $_ -Files $Files) })
        {
            New-DocsCheckFinding -Path $doc.Path -LineNumber $covers.Line -Rule 'covers' -Message "`"$glob`" matches no file, so no change asks for a review of this page. Name the file that took its place, or remove the entry"
        }
    }
}

Export-ModuleMember -Function Test-DocsCheckCoversMatch, Get-DocsCheckCoversFinding
