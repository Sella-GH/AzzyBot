# The logic of scripts/Test-Documentation.ps1: the run of every rule over the Markdown files of a repository, the sorted report and the two rewrites.
# docs/000-handbook/030-documentation.md owns the rules and docs/500-operations/160-documentation-check.md describes them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckCovers.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckEntryPoint.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFiles.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFrontMatter.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckIndex.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckLinks.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckMarkdown.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckNeighbour.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckNumbering.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckProse.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckSentenceRule.psm1')

function Get-DocsCheckOrderedFinding
{
    <#
    .SYNOPSIS
    The findings ordered by path, line, rule and message, compared by UTF-16 code unit.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [pscustomobject[]]$Findings = @()
    )

    $sorted = [pscustomobject[]]$Findings.Clone()
    $compare = [System.Comparison[pscustomobject]] {
        param($first, $second)
        $result = [string]::CompareOrdinal($first.Path, $second.Path)
        if ($result -eq 0)
        {
            $result = $first.Line.CompareTo($second.Line)
        }
        if ($result -eq 0)
        {
            $result = [string]::CompareOrdinal($first.Rule, $second.Rule)
        }
        if ($result -eq 0)
        {
            $result = [string]::CompareOrdinal($first.Message, $second.Message)
        }
        $result
    }
    [array]::Sort($sorted, [System.Collections.Generic.Comparer[pscustomobject]]::Create($compare))

    return $sorted
}

function Format-DocsCheckReport
{
    <#
    .SYNOPSIS
    The lines of the report: a line path:line: [rule] message for each finding, sorted, then for each notice, and the total, or the OK line when there is no finding.
    .DESCRIPTION
    A run without a finding that could not check every link into a neighbour prints no OK line, because it has not passed all of its checks.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [pscustomobject[]]$Findings = @(),

        [AllowEmptyCollection()]
        [pscustomobject[]]$Notices = @(),

        [Parameter(Mandatory)]
        [int]$FileCount,

        [int]$Unchecked = 0
    )

    foreach ($item in @(Get-DocsCheckOrderedFinding -Findings $Findings) + $Notices)
    {
        "$($item.Path):$($item.Line): [$($item.Rule)] $($item.Message)"
    }

    if ($Findings.Count -eq 0 -and $Unchecked -gt 0)
    {
        return "docs-check: no finding in $FileCount files, but $Unchecked link(s) and path(s) into missing neighbours were NOT checked"
    }
    if ($Findings.Count -eq 0)
    {
        return "docs-check: OK, $FileCount files checked"
    }

    return "docs-check: $($Findings.Count) finding(s)"
}

function Get-DocsCheckDocument
{
    <#
    .SYNOPSIS
    The parsed documents that the rules check, in ordinal order of the path.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [AllowEmptyCollection()]
        [string[]]$Exclude = @(),

        [AllowEmptyCollection()]
        [string[]]$Folders = @()
    )

    foreach ($path in Get-DocsCheckDocumentFile -Root $Root -Exclude $Exclude)
    {
        $file = Read-DocsCheckFile -Root $Root -RelativePath $path
        ConvertTo-DocsCheckDocument -Path $path -Text $file.Text -ByteCount $file.ByteCount -Folders $Folders
    }
}

function Assert-DocsCheckFolder
{
    <#
    .SYNOPSIS
    Throws when a further folder of the configuration holds no document, because a misspelled name would otherwise pass without a check.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$Documents,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Folders
    )

    foreach ($folder in $Folders)
    {
        if (@($Documents | Where-Object { $_.Folder -ceq $folder }).Count -eq 0)
        {
            throw "scripts/checks.json names the folder $folder in documentation.folders, which holds no document"
        }
    }
}

function Get-DocsCheckResult
{
    <#
    .SYNOPSIS
    Runs every rule over the Markdown files of a repository.
    .DESCRIPTION
    Today is the date as yyyy-MM-dd that last_reviewed must not exceed.
    When omitted it is the date of the clock that is furthest ahead of UTC, because the check can run in UTC while the author wrote the local date.
    Neighbours follows the links into the repositories of documentation.neighbours too, and NeighbourPath names other folders for them.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Findings, sorted, and Notices, which fail nothing, each with Path, Line, Rule and Message, FileCount, and Unchecked, the number of links and paths into missing neighbours.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [string]$Today = [System.TimeProvider]::System.GetUtcNow().UtcDateTime.AddHours(14).ToString(
            'yyyy-MM-dd', [cultureinfo]::InvariantCulture),

        [switch]$Neighbours,

        [AllowEmptyCollection()]
        [string[]]$NeighbourPath = @()
    )

    # The rules read files through .NET, which does not know the location of PowerShell
    $full = Resolve-DocsCheckRoot -Path $Root
    $configuration = (Get-CheckConfiguration -Root $full).Documentation
    $chosen = @{ Root = $full; Exclude = $configuration.Exclude; Folders = $configuration.Folders }
    $all = [pscustomobject[]]@(Get-DocsCheckDocument @chosen)
    Assert-DocsCheckFolder -Documents $all -Folders $configuration.Folders

    $beside = [pscustomobject]@{ Findings = @(); Notices = @(); Unchecked = 0 }
    if ($Neighbours)
    {
        if ($configuration.Neighbours.Count -eq 0)
        {
            throw '-Neighbours needs the repositories in documentation.neighbours of scripts/checks.json'
        }
        $repositories = @(Resolve-DocsCheckNeighbour -Root $full -Names $configuration.Neighbours -Paths $NeighbourPath)
        $beside = Get-DocsCheckNeighbourResult -Documents $all -Root $full -Repositories $repositories
    }

    $findings = [System.Collections.Generic.List[object]]::new()
    $findings.AddRange([object[]]@($beside.Findings))
    $findings.AddRange([object[]]@(Get-DocsCheckLinkFinding -Documents $all -Root $full))
    $findings.AddRange([object[]]@(Get-DocsCheckFrontMatterFinding -Documents $all -Root $full -Today $Today))
    $files = [string[]]@(Get-DocsCheckRepositoryFile -Root $full)
    $findings.AddRange([object[]]@(Get-DocsCheckCoversFinding -Documents $all -Files $files))
    $findings.AddRange([object[]]@(Get-DocsCheckNumberingFinding -Documents $all -Unnumbered $configuration.Unnumbered))
    $findings.AddRange([object[]]@(Get-DocsCheckProseFinding -Documents $all))
    $findings.AddRange([object[]]@(Get-DocsCheckSentenceFinding -Documents $all))
    $findings.AddRange([object[]]@(Get-DocsCheckEntryPointFinding -Documents $all))
    $findings.AddRange([object[]]@(Get-DocsCheckIndexFinding -Documents $all -Root $full))

    return [pscustomobject]@{
        Findings = @(Get-DocsCheckOrderedFinding -Findings $findings.ToArray())
        Notices = @(Get-DocsCheckSizeNotice -Documents $all) + @($beside.Notices)
        FileCount = $all.Length
        Unchecked = $beside.Unchecked
    }
}

function Resolve-DocsCheckRoot
{
    <#
    .SYNOPSIS
    The absolute path of a root argument, a relative one resolved against the location of PowerShell and not the directory of the process.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Path
    )

    $full = [System.IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path))

    return [System.IO.Path]::TrimEndingDirectorySeparator($full)
}

function Invoke-DocsCheck
{
    <#
    .SYNOPSIS
    Runs the documentation check, or the rewrites that the switches ask for, and returns the result without printing anything.
    .DESCRIPTION
    FixSentences rewrites the sentences first and WriteIndex then writes the index, and neither runs the rules.
    The exit code is 0 for no findings or a finished rewrite, 1 for findings and 2 for a root that is no directory.
    A rewrite that cannot be done, a configuration that cannot be read and a neighbour that is asked for wrongly throw.
    Neighbours and NeighbourPath are those of Get-DocsCheckResult, and a rewrite takes neither of them.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with ExitCode, Output and Error, the last two as arrays of lines.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [string]$Root = '.',

        [switch]$WriteIndex,

        [switch]$FixSentences,

        [switch]$Neighbours,

        [AllowEmptyCollection()]
        [string[]]$NeighbourPath = @()
    )

    $full = Resolve-DocsCheckRoot -Path $Root
    if (-not [System.IO.Directory]::Exists($full))
    {
        return [pscustomobject]@{ ExitCode = 2; Output = @(); Error = @("docs-check: root `"$full`" is not a directory") }
    }

    if ($NeighbourPath.Count -gt 0 -and -not $Neighbours)
    {
        throw '-NeighbourPath needs -Neighbours'
    }
    if ($WriteIndex -or $FixSentences)
    {
        if ($Neighbours)
        {
            throw '-Neighbours checks and -WriteIndex and -FixSentences rewrite, so run them one after the other'
        }
        $configuration = (Get-CheckConfiguration -Root $full).Documentation
        $output = [System.Collections.Generic.List[string]]::new()
        if ($FixSentences)
        {
            $paths = [string[]]@(Get-DocsCheckDocumentFile -Root $full -Exclude $configuration.Exclude)
            $done = Repair-DocsCheckSentence -Root $full -Paths $paths -Folders $configuration.Folders
            $output.Add("docs-check: $($done.Lines) line(s) rewritten in $($done.Files) file(s)")
        }
        if ($WriteIndex)
        {
            $chosen = @{ Root = $full; Exclude = $configuration.Exclude; Folders = $configuration.Folders }
            $documents = [pscustomobject[]]@(Get-DocsCheckDocument @chosen)
            $written = Write-DocsCheckIndex -Root $full -Documents $documents
            $output.Add("docs-check: docs/README.md $(if ($written) { 'written' } else { 'already current' })")
        }

        return [pscustomobject]@{ ExitCode = 0; Output = $output.ToArray(); Error = @() }
    }

    $result = Get-DocsCheckResult -Root $full -Neighbours:$Neighbours -NeighbourPath $NeighbourPath
    $findingCount = @($result.Findings).Count
    $report = @{
        Findings = $result.Findings
        Notices = $result.Notices
        FileCount = $result.FileCount
        Unchecked = $result.Unchecked
    }

    return [pscustomobject]@{
        ExitCode = $(if ($findingCount -eq 0) { 0 } else { 1 })
        Output = @(Format-DocsCheckReport @report)
        Error = @()
    }
}

Export-ModuleMember -Function Get-DocsCheckResult, Invoke-DocsCheck
