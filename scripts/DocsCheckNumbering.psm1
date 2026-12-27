# The numbering rule of the documentation check: the folders and pages under docs/ carry three digit numbers, which give the reading order.
# docs/000-handbook/030-documentation.md owns the rule.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')

$script:FolderName = [regex]::new('^([0-9]{3})-[a-z0-9]+(?:-[a-z0-9]+)*\z', 'CultureInvariant')
$script:PageName = [regex]::new('^([0-9]{3})-[a-z0-9]+(?:-[a-z0-9]+)*\.md\z', 'CultureInvariant')
$script:FixedName = @{
    '000' = '000-handbook'
    '100' = '100-architecture'
    '200' = '200-development'
    '300' = '300-guides'
    '400' = '400-reference'
    '500' = '500-operations'
    '600' = '600-knowledge'
    '800' = '800-plans'
    '900' = '900-templates'
}
# Folders whose pages need no number
$script:FreeFolder = @('300-guides', '800-plans', '900-templates')

function Get-DocsCheckFolderProblem
{
    <#
    .SYNOPSIS
    What is wrong with the name of a folder directly below docs/, or $null.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    $match = $script:FolderName.Match($Name)
    if (-not $match.Success)
    {
        return "the folder docs/$Name is not named NNN-name (three digits, then lower-case words with hyphens)"
    }

    $fixed = $script:FixedName[$match.Groups[1].Value]
    if ($null -ne $fixed -and $fixed -cne $Name)
    {
        return "the folder docs/$Name must be named $fixed, the number $($match.Groups[1].Value) is fixed"
    }

    return $null
}

function Get-DocsCheckNumberingFinding
{
    <#
    .SYNOPSIS
    The numbering findings of the documents under docs/.
    .DESCRIPTION
    A folder directly below docs/ is named NNN-name and gets at most one finding, on its first document.
    A page in a numbered folder is named NNN-name.md, and the pages of one folder do not share a number.
    A README.md, the folders 300-guides, 800-plans and 900-templates and the globs of Unnumbered need no number.
    docs/site/ and docs/README.md are free of both rules, and any other file directly in docs/ is a finding.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, Line, Rule and Message.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$Documents,

        [AllowEmptyCollection()]
        [string[]]$Unnumbered = @()
    )

    $matcher = [regex[]]@(New-PathGlobMatcher -Globs $Unnumbered -DotSegment)
    $folders = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $numbers = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($doc in $Documents)
    {
        $path = $doc.Path
        if ($path -cnotmatch '^docs/' -or $path -ceq 'docs/README.md' -or $path -cmatch '^docs/site/')
        {
            continue
        }

        $segments = $path.Split('/')
        if ($segments.Length -eq 2)
        {
            New-DocsCheckFinding -Path $path -LineNumber 1 -Rule 'numbering' -Message 'a document belongs in a numbered folder of docs/, and only README.md lies directly in docs/'
            continue
        }

        $folder = $segments[1]
        if ($folders.Add($folder))
        {
            $problem = Get-DocsCheckFolderProblem -Name $folder
            if ($problem)
            {
                New-DocsCheckFinding -Path $path -LineNumber 1 -Rule 'numbering' -Message $problem
            }
        }

        $name = $segments[$segments.Length - 1]
        if (-not $script:FolderName.IsMatch($folder) -or $script:FreeFolder -ccontains $folder -or
            $name -ceq 'README.md' -or
            (Test-PathGlob -Matcher $matcher -Path $path))
        {
            continue
        }

        $match = $script:PageName.Match($name)
        if (-not $match.Success)
        {
            New-DocsCheckFinding -Path $path -LineNumber 1 -Rule 'numbering' -Message 'the page is not named NNN-name.md (three digits, then lower-case words with hyphens)'
            continue
        }

        $key = "$($path.Substring(0, $path.Length - $name.Length))$($match.Groups[1].Value)"
        $first = $null
        if ($numbers.TryGetValue($key, [ref]$first))
        {
            New-DocsCheckFinding -Path $path -LineNumber 1 -Rule 'numbering' -Message "the number $($match.Groups[1].Value) is also that of $first"
        }
        else
        {
            $numbers[$key] = $path
        }
    }
}

Export-ModuleMember -Function Get-DocsCheckNumberingFinding
