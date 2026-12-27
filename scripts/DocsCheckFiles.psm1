# The files of the documentation check: the files of a repository, its Markdown files, those of them that are checked, and their bytes.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')

$script:SkippedDirectory = [System.Collections.Generic.HashSet[string]]::new(
    [string[]]@('.git', 'node_modules', 'artifacts', 'bin', 'obj', '.local'), [System.StringComparer]::Ordinal)
$script:SkippedPath = [System.Collections.Generic.HashSet[string]]::new(
    [string[]]@('docs/site/_site'), [System.StringComparer]::Ordinal)
$script:EntryOptions = [System.IO.EnumerationOptions]@{ AttributesToSkip = 0 }

function Test-DocsCheckGitWorkTree
{
    <#
    .SYNOPSIS
    Whether a directory is inside a git work tree, and false when git cannot be started.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    try
    {
        $result = Invoke-Git -Path $Root -ArgumentList @('rev-parse', '--is-inside-work-tree') -OnFailure Result
    }
    catch [System.ComponentModel.Win32Exception]
    {
        # A git that cannot be started says no more than a folder outside every work tree, so the caller walks the folders
        return $false
    }

    return $result.ExitCode -eq 0 -and $result.Output.Trim() -ceq 'true'
}

function Add-DocsCheckWalkedFile
{
    <#
    .SYNOPSIS
    Adds the files below a directory whose names match the pattern to the set, without the generated directories and without links.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Relative,

        [Parameter(Mandatory)]
        [string]$NamePattern,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.SortedSet[string]]$FoundPaths
    )

    $directory = [System.IO.DirectoryInfo]::new([System.IO.Path]::Combine($Root, $Relative))
    foreach ($entry in $directory.EnumerateFileSystemInfos('*', $script:EntryOptions))
    {
        if ($null -ne $entry.LinkTarget)
        {
            continue
        }
        $path = if ($Relative -ceq '') { $entry.Name } else { "$Relative/$($entry.Name)" }
        if ($entry -is [System.IO.DirectoryInfo])
        {
            if (-not $script:SkippedDirectory.Contains($entry.Name) -and -not $script:SkippedPath.Contains($path))
            {
                Add-DocsCheckWalkedFile -Root $Root -Relative $path -NamePattern $NamePattern -FoundPaths $FoundPaths
            }
        }
        elseif ($entry.Name -cmatch $NamePattern)
        {
            $null = $FoundPaths.Add($path)
        }
    }
}

function Get-DocsCheckRepositoryFile
{
    <#
    .SYNOPSIS
    The files of a repository as unique root-relative paths with forward slashes, in ordinal order, or with MarkdownOnly its Markdown files.
    .DESCRIPTION
    Inside a git work tree the tracked and the untracked, not ignored files count, and a tracked file that is deleted in the work tree does not.
    Elsewhere the directories .git, node_modules, artifacts, bin, obj and .local and docs/site/_site are skipped.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [switch]$MarkdownOnly
    )

    # .NET and a started program do not know the location of PowerShell
    $Root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Root)
    $found = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    if (Test-DocsCheckGitWorkTree -Root $Root)
    {
        $pathspec = $MarkdownOnly ? '*.md' : '.'
        $listed = Invoke-Git -Path $Root -ArgumentList @(
            'ls-files', '-z', '--cached', '--others', '--exclude-standard', '--', $pathspec) -OnFailure Result
        if ($listed.ExitCode -ne 0)
        {
            throw "git ls-files failed (exit code $($listed.ExitCode)): $($listed.Error.Trim())"
        }
        foreach ($path in $listed.Output.Split([char]0))
        {
            $full = [System.IO.Path]::Combine($Root, $path)
            if ($path.Length -gt 0 -and ([System.IO.File]::Exists($full) -or [System.IO.Directory]::Exists($full)))
            {
                $null = $found.Add($path)
            }
        }
    }
    else
    {
        $pattern = $MarkdownOnly ? '\.md\z' : '.'
        Add-DocsCheckWalkedFile -Root $Root -Relative '' -NamePattern $pattern -FoundPaths $found
    }

    $files = [string[]]::new($found.Count)
    $found.CopyTo($files)

    return $files
}

function Get-DocsCheckMarkdownFile
{
    <#
    .SYNOPSIS
    The Markdown files of a repository, as Get-DocsCheckRepositoryFile lists them.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    return Get-DocsCheckRepositoryFile -Root $Root -MarkdownOnly
}

function Get-DocsCheckDocumentFile
{
    <#
    .SYNOPSIS
    The Markdown files that the rules check and the index lists: those of Get-DocsCheckMarkdownFile without the globs of Exclude.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [AllowEmptyCollection()]
        [string[]]$Exclude = @()
    )

    $matcher = [regex[]]@(New-PathGlobMatcher -Globs $Exclude -DotSegment)
    foreach ($path in Get-DocsCheckMarkdownFile -Root $Root)
    {
        if (-not (Test-PathGlob -Matcher $matcher -Path $path))
        {
            $path
        }
    }
}

function Read-DocsCheckFile
{
    <#
    .SYNOPSIS
    The text and the size of a file of the repository.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Text, the file read as UTF-8, and ByteCount, its size in bytes, a byte order mark included.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    $bytes = [System.IO.File]::ReadAllBytes(
        [System.IO.Path]::Combine(
            $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Root), $RelativePath))

    return [pscustomobject]@{ Text = [System.Text.Encoding]::UTF8.GetString($bytes); ByteCount = $bytes.Length }
}

Export-ModuleMember -Function Get-DocsCheckRepositoryFile, Get-DocsCheckMarkdownFile, Get-DocsCheckDocumentFile,
Read-DocsCheckFile
