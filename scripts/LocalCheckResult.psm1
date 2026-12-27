# The file of the results that a branch has: each part and each test folder that passed, with the commit on which it ran.
# LocalCheckRepeat.psm1 decides which of them still count, and docs/500-operations/100-repeat-of-the-local-check.md describes the file.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'ProcessRunner.psm1')

$script:FilesKept = 50
# A file of another form is not read, so a change of the keys takes the next number
$script:Form = 1
$script:Key = @{
    File = @('form', 'branch', 'base', 'mergeBase', 'head', 'versions', 'parts', 'folders')
    Part = @('name', 'commit', 'ranAt', 'steps')
    Folder = @('name', 'system', 'commit', 'ranAt')
    Step = @('step', 'status', 'detail')
}
# The programs of the machine that a step can start and that no file of the repository pins
# On Windows a script for Git Bash with the plain name npm lies beside the batch file
$script:Program = @('git', 'dotnet', 'node', ($IsWindows ? 'npm.cmd' : 'npm'), 'python', 'python3', 'docker', 'gh')
if (-not $IsWindows)
{
    # On Windows the Bash of Git runs the hook tests, and a bash on PATH can be that of another system
    $script:Program += 'bash'
}

function Get-LocalCheckResultPath
{
    <#
    .SYNOPSIS
    The path of the results of a branch: local-check/results/<SHA-256 of its name>.json in the common Git directory.
    .DESCRIPTION
    They have a folder of their own, because the stamps beside it are counted, and only the newest of them stay.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Branch
    )

    $common = Invoke-Git -Path $Root -ArgumentList @('rev-parse', '--path-format=absolute', '--git-common-dir')
    # A name can hold a slash, and two names can differ only in their capital letters
    $hash = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Branch))

    return Join-Path @($common)[0] "local-check/results/$([System.Convert]::ToHexStringLower($hash)).json"
}

function Get-LocalCheckVersion
{
    <#
    .SYNOPSIS
    The versions on which a result depends beside the files of the repository: PowerShell, the system, and the programs of the machine as they answer in the repository.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $system = [System.Runtime.InteropServices.RuntimeInformation]
    $programs = foreach ($name in $script:Program)
    {
        $command = Get-Command $name -CommandType Application -ErrorAction Ignore | Select-Object -First 1
        if (-not $command)
        {
            continue
        }
        try
        {
            $request = @{
                FilePath = $command.Source
                ArgumentList = @('--version')
                WorkingDirectory = $Root
                TimeoutSeconds = 30
            }
            $answer = Invoke-Process @request
            "$name $(@($answer.Lines) | Select-Object -First 1)"
        }
        catch [System.ComponentModel.Win32Exception]
        {
            # A file of this name that is no program, which the steps cannot start either
            "$name does not start"
        }
    }

    return [string[]]@(
        "PowerShell $($PSVersionTable.PSVersion)"
        "$($system::OSDescription) $($system::ProcessArchitecture)"
        $programs
    )
}

function Test-ResultEntry
{
    <#
    .SYNOPSIS
    Whether a value read from JSON is an object with the keys of a kind, a full commit name and a time.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [ValidateSet('File', 'Part', 'Folder', 'Step')]
        [string]$Kind
    )

    if ($InputObject -isnot [System.Management.Automation.PSCustomObject])
    {
        return $false
    }
    $names = @($InputObject.PSObject.Properties.Name)
    if (@($script:Key[$Kind] | Where-Object { $_ -cnotin $names }).Count -gt 0)
    {
        return $false
    }
    if ($Kind -eq 'Step')
    {
        return $InputObject.status -cin 'PASS', 'SKIP'
    }
    # git takes the commit as an argument, so it is nothing but a commit name
    $commitName = '^[0-9a-f]{40,64}\z'
    if ($Kind -eq 'File')
    {
        return $InputObject.head -cmatch $commitName
    }

    return $InputObject.commit -cmatch $commitName -and $InputObject.ranAt -is [System.DateTimeOffset]
}

function Get-LocalCheckResult
{
    <#
    .SYNOPSIS
    The results of a branch, or $null when it has none or the file cannot be read.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with form, branch, base, mergeBase, head, versions, parts and folders.
    Each part has name, commit, ranAt, a DateTimeOffset, and steps with step, status and detail, and each folder has name, system, commit and ranAt.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Branch
    )

    $path = Get-LocalCheckResultPath -Root $Root -Branch $Branch
    if (-not (Test-Path -LiteralPath $path -PathType Leaf))
    {
        return $null
    }
    try
    {
        $result = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -DateKind Offset
    }
    catch [System.ArgumentException], [System.IO.IOException], [System.UnauthorizedAccessException]
    {
        # Without the results everything runs, so a broken or locked file only costs time
        return $null
    }
    if (-not (Test-ResultEntry -InputObject $result -Kind File) -or $result.form -ne $script:Form -or
        $result.branch -cne $Branch)
    {
        return $null
    }
    $entries = @(
        foreach ($entry in @($result.parts)) { @{ InputObject = $entry; Kind = 'Part' } }
        foreach ($entry in @($result.folders)) { @{ InputObject = $entry; Kind = 'Folder' } }
    )
    if (@($entries | Where-Object { -not (Test-ResultEntry @_) }).Count -gt 0)
    {
        return $null
    }
    $steps = @(foreach ($part in @($result.parts)) { foreach ($step in @($part.steps)) { $step } })
    if (@($steps | Where-Object { -not (Test-ResultEntry -InputObject $_ -Kind Step) }).Count -gt 0)
    {
        return $null
    }

    return $result
}

function Remove-LocalCheckResult
{
    <#
    .SYNOPSIS
    Deletes the results of a branch, and throws an IOException when they stay, because the next run would trust them.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Branch
    )

    $path = Get-LocalCheckResultPath -Root $Root -Branch $Branch
    if (-not (Test-Path -LiteralPath $path -PathType Leaf))
    {
        return
    }
    try
    {
        [System.IO.File]::Delete($path)
    }
    catch [System.IO.IOException], [System.UnauthorizedAccessException]
    {
        $message = "The results of the earlier runs cannot be deleted, and the next run would trust them: $path"
        throw [System.IO.IOException]::new($message, $_.Exception)
    }
}

function Save-LocalCheckResult
{
    <#
    .SYNOPSIS
    Writes the results of a branch in place of its earlier ones, and deletes the oldest files beyond 50.
    .DESCRIPTION
    A file that cannot be written gives a warning, because only the next run takes longer without it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Branch,

        [Parameter(Mandatory)]
        [string]$Base,

        [Parameter(Mandatory)]
        [string]$MergeBase,

        [Parameter(Mandatory)]
        [string]$Head,

        [Parameter(Mandatory)]
        [string[]]$Versions,

        # Each with name, commit, ranAt and steps
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$PartResults,

        # Each with name, system, commit and ranAt
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$FolderResults
    )

    $result = [ordered]@{
        form = $script:Form
        branch = $Branch
        base = $Base
        mergeBase = $MergeBase
        head = $Head
        versions = $Versions
        parts = $PartResults
        folders = $FolderResults
    }
    $path = Get-LocalCheckResultPath -Root $Root -Branch $Branch
    $directory = Split-Path -Parent $path
    # Written beside the file and then moved, so that a run at the same time never reads half of it
    $temporary = "$path.$([guid]::NewGuid().ToString('N')).tmp"
    try
    {
        $null = [System.IO.Directory]::CreateDirectory($directory)
        [System.IO.File]::WriteAllText($temporary, (ConvertTo-Json -InputObject $result -Depth 5))
        [System.IO.File]::Move($temporary, $path, $true)
    }
    catch [System.IO.IOException], [System.UnauthorizedAccessException]
    {
        Write-Warning "The results of this run were not saved, so the next run repeats more: $($_.Exception.Message)"
        if (Test-Path -LiteralPath $temporary)
        {
            Remove-Item -LiteralPath $temporary -Force -ErrorAction Continue
        }
        return
    }
    Get-ChildItem -LiteralPath $directory -Filter '*.json' -File |
        Sort-Object -Property LastWriteTimeUtc -Descending |
        Select-Object -Skip $script:FilesKept | Remove-Item -Force -ErrorAction Continue
}

Export-ModuleMember -Function Get-LocalCheckResultPath, Get-LocalCheckVersion, Get-LocalCheckResult,
Remove-LocalCheckResult, Save-LocalCheckResult
