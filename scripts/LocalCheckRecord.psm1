# The record of the files that were checked in the state that it names, and the test folders whose result it already says.
# docs/500-operations/090-choice-of-the-script-tests.md#files-that-were-checked describes when a run leaves such a folder out.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckTestGraph.psm1')

$script:TestRoot = 'tests/scripts'
$script:RecordPath = 'scripts/checked-files.sha256'

function Get-CheckedFileHash
{
    <#
    .SYNOPSIS
    The SHA-256 of the content of a file as lower-case hexadecimal digits, the same for LF and for CRLF.
    .DESCRIPTION
    A checkout may have either line ending. A file with a NUL byte is binary, and every byte of it counts.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [byte[]]$Content
    )

    $text = [System.Text.Encoding]::Latin1.GetString($Content)
    if (-not $text.Contains("`0"))
    {
        $text = $text.Replace("`r`n", "`n")
    }
    $bytes = [System.Text.Encoding]::Latin1.GetBytes($text)

    return [System.Convert]::ToHexStringLower([System.Security.Cryptography.SHA256]::HashData($bytes))
}

function Read-CheckedFileRecord
{
    <#
    .SYNOPSIS
    The hash of each path in the record of a repository, or an empty dictionary when it has no record.
    #>
    [OutputType([System.Collections.Generic.Dictionary[string, string]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $record = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    $full = Join-Path $Root $script:RecordPath
    if (-not (Test-Path -LiteralPath $full -PathType Leaf))
    {
        return $record
    }
    foreach ($line in [System.IO.File]::ReadAllLines($full))
    {
        $match = [regex]::Match($line, '^(?<hash>[0-9a-f]{64})  (?<path>\S.*)\z')
        if (-not $match.Success)
        {
            throw [System.IO.InvalidDataException]::new(
                "$script:RecordPath has a line that is no SHA-256 with two spaces and a path: $line")
        }
        $record[$match.Groups['path'].Value] = $match.Groups['hash'].Value
    }

    return $record
}

function Compare-CheckedFile
{
    <#
    .SYNOPSIS
    What became of the files of the record.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Same, the paths whose file has the content of the record, and Gone, the paths that are no file of the graph.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Graph
    )

    $record = Read-CheckedFileRecord -Root $Graph.Root

    $same = [System.Collections.Generic.List[string]]::new()
    $gone = [System.Collections.Generic.List[string]]::new()
    foreach ($path in $record.Keys)
    {
        if (-not $Graph.Node.ContainsKey($path))
        {
            $gone.Add($path)
            continue
        }
        $content = [System.IO.File]::ReadAllBytes((Join-Path $Graph.Root $path))
        if ((Get-CheckedFileHash -Content $content) -ceq $record[$path])
        {
            $same.Add($path)
        }
    }

    return [pscustomobject]@{ Same = $same.ToArray(); Gone = $gone.ToArray() }
}

function Get-CheckedTestFolder
{
    <#
    .SYNOPSIS
    The folders of tests/scripts whose files, and all files that they use, are as the record says, sorted.
    .DESCRIPTION
    A folder that lost a file of the record, or that uses the name of a lost one, is never one of them.
    A name that neither the graph nor the record knows changes nothing, because it may be plain text or an optional file.
    A folder with a file that reads the repository is never one of them, because the graph does not know what that file depends on.
    Without a graph of every file no folder is one.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Graph,

        [Parameter(Mandatory)]
        [pscustomobject]$Comparison
    )

    if (-not $Graph.Valid -or $Comparison.Same.Count -eq 0)
    {
        return [string[]]@()
    }
    $ignoreCase = [System.StringComparer]::OrdinalIgnoreCase
    $known = [System.Collections.Generic.HashSet[string]]::new([string[]]$Comparison.Same, $ignoreCase)
    $lostNames = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
    $cutFolders = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
    foreach ($path in $Comparison.Gone)
    {
        $null = $lostNames.Add(@($path -split '/')[-1])
        if ($path -like "$script:TestRoot/*/*")
        {
            $null = $cutFolders.Add(@($path -split '/')[2])
        }
    }
    $folders = $Graph.Node.Keys | Where-Object { $_ -like "$script:TestRoot/*/*" } |
        Group-Object -Property { @($_ -split '/')[2] }

    return [string[]]@(foreach ($folder in $folders | Sort-Object -Property Name -Culture 'en-US' -CaseSensitive)
        {
            $used = @(Get-LocalCheckUsedFile -Graph $Graph -Paths $folder.Group)
            $open = @($used | Where-Object {
                    -not $known.Contains($_) -or $Graph.ReadsRepository.Contains($_) -or
                    $lostNames.Overlaps($Graph.Node[$_])
                })
            if ($open.Count -eq 0 -and -not $cutFolders.Contains($folder.Name))
            {
                "$script:TestRoot/$($folder.Name)"
            }
        })
}

function Select-OpenTestFolder
{
    <#
    .SYNOPSIS
    The test folders that a run still needs: the given ones without those that the record says were checked in this state.
    .DESCRIPTION
    Folders may hold tests/scripts for every folder, which becomes a list only when the record leaves one out.
    A named folder always stays, because a path rule chose it for a file that the graph does not know.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Graph,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Folders,

        [AllowEmptyCollection()]
        [string[]]$Named = @()
    )

    $tests = @($Graph.Node.Keys | Where-Object { $_ -like "$script:TestRoot/*.Tests.ps1" })
    $isEvery = $script:TestRoot -in $Folders
    if ($isEvery -and @($tests | Where-Object { $_ -notlike "$script:TestRoot/*/*" }).Count -gt 0)
    {
        # A test file outside a folder runs only with tests/scripts as a whole
        return $Folders
    }
    $checked = @(Get-CheckedTestFolder -Graph $Graph -Comparison (Compare-CheckedFile -Graph $Graph))
    if ($checked.Count -eq 0)
    {
        return $Folders
    }
    $wanted = if ($isEvery) { foreach ($test in $tests) { @($test -split '/')[0..2] -join '/' } } else { $Folders }

    return [string[]]@($wanted | Where-Object { $_ -notin $checked -or $_ -in $Named } |
            Sort-Object -Culture 'en-US' -CaseSensitive -Unique)
}

Export-ModuleMember -Function Get-CheckedFileHash, Read-CheckedFileRecord, Select-OpenTestFolder
