# The stamp of a passed local check: a file in the Git directory that names the commit and what the run passed on it.
# -Push pushes only after a run that wrote it, -PostStatus reads it, and docs/500-operations/030-local-check.md#the-stamp describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitStatus.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckParts.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckPester.psm1')

$script:StampsKept = 50
$script:StampKey = @('tree', 'head', 'base', 'parts', 'pester', 'skipped', 'kept', 'passedAt', 'steps')

function Get-LocalCheckStampPath
{
    <#
    .SYNOPSIS
    The path of the stamp of a commit: local-check/<commit>.json in the common Git directory, which every worktree of the clone shares.
    .DESCRIPTION
    A name that is no full commit name throws, because it would name another file.
    .PARAMETER GitDirectory
    The common Git directory from Get-LocalCheckState, for a caller that has the state and so needs no further start of git.
    #>
    [OutputType([string])]
    [CmdletBinding(DefaultParameterSetName = 'Root')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Root')]
        [string]$Root,

        [Parameter(Mandatory, ParameterSetName = 'GitDirectory')]
        [string]$GitDirectory,

        [Parameter(Mandatory)]
        [string]$Commit
    )

    if ($Commit -cnotmatch '^[0-9a-f]{40,64}\z')
    {
        throw "'$Commit' is not a full commit name."
    }
    if (-not $GitDirectory)
    {
        $question = @('rev-parse', '--path-format=absolute', '--git-common-dir')
        $GitDirectory = @(Invoke-Git -Path $Root -ArgumentList $question)[0]
    }

    return Join-Path $GitDirectory "local-check/$Commit.json"
}

function Get-LocalCheckState
{
    <#
    .SYNOPSIS
    The state of the repository that a stamp ties to a commit, and where its stamps are.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Head and Tree, the full names, Branch, the name of the checked-out branch, GitDirectory, the common Git directory, and Clean.
    Branch is empty for a detached HEAD, and without a commit all four texts are empty.
    Clean is true without a changed, staged or untracked file that .gitignore does not cover, and false when git cannot tell.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    # All in one call, because the tests of the local check ask for them hundreds of times
    $names = @(Invoke-Git -Path $Root -ArgumentList @(
            'rev-parse', '--path-format=absolute', '--git-common-dir', 'HEAD^{commit}', 'HEAD^{tree}'
            '--symbolic-full-name', 'HEAD') -OnFailure Null)
    $hasCommit = $names.Count -eq 4
    $isOnBranch = $hasCommit -and $names[3] -cmatch '^refs/heads/'
    try
    {
        $clean = @(Get-GitStatusEntry -WorkingDirectory $Root).Count -eq 0
    }
    catch [System.InvalidOperationException]
    {
        # A tree that git cannot read gets no stamp
        $clean = $false
    }

    return [pscustomobject]@{
        Head = $hasCommit ? $names[1] : ''
        Tree = $hasCommit ? $names[2] : ''
        Branch = $isOnBranch ? $names[3] -creplace '^refs/heads/' : ''
        GitDirectory = $hasCommit ? $names[0] : ''
        Clean = $clean
    }
}

function Remove-LocalCheckStamp
{
    <#
    .SYNOPSIS
    Deletes the stamp of a commit, so a run that fails leaves no stamp of an earlier run on it behind.
    #>
    [CmdletBinding()]
    param(
        # Both from Get-LocalCheckState, and empty in a repository without a commit
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$GitDirectory,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Commit
    )

    if ($Commit)
    {
        $path = Get-LocalCheckStampPath -GitDirectory $GitDirectory -Commit $Commit
        Remove-Item -LiteralPath $path -Force -ErrorAction Ignore
    }
}

function Write-LocalCheckStamp
{
    <#
    .SYNOPSIS
    Writes the stamp of a run and returns whether it did, with the lines to print.
    .DESCRIPTION
    The stamp needs a run on a clean working tree that stayed as it was, in which every step of the context left a row and passed.
    A skipped step blocks it, unless the definition gives a reason why the step may be skipped. The stamp then names the step.
    A result that the run kept from an earlier one counts like one of its own, and the stamp names it with its commit.
    When the parts and Pester folders of the run do not cover the change from the base, the line also names what is still missing.
    The clean tree is why HEAD^{tree} names exactly what the run checked.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Written and Message, the path of the stamp or the reason why there is none.
    Written tells the push that this run wrote the stamp, because a run in another worktree can have written one for the same commit.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [pscustomobject]$StateBefore,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Row
    )

    $refuse = { param([string]$Reason) [pscustomobject]@{ Written = $false; Message = "No stamp: $Reason" } }
    $ran = @(foreach ($entry in $Row) { $entry.Step })
    $silent = @($Context.StepName | Where-Object { $_ -notin $ran })
    if ($silent.Count -gt 0)
    {
        return & $refuse "$($silent.Count) step(s) left no result: $($silent -join ', ')."
    }
    $blocking = @($Row | Where-Object { $_.Status -ne 'PASS' -and -not ($_.Status -eq 'SKIP' -and $_.MaySkip) })
    if ($blocking.Count -gt 0)
    {
        return & $refuse "$($blocking.Count) step(s) did not pass: $($blocking.Step -join ', ')."
    }
    if (-not $StateBefore.Clean)
    {
        return & $refuse 'the working tree held uncommitted changes before the run, which the check cannot tie to a commit. Commit them and run the check again.'
    }
    $root = $Context.Root
    $after = Get-LocalCheckState -Root $root
    if (-not $after.Clean -or -not $after.Head -or $after.Head -ne $StateBefore.Head)
    {
        return & $refuse 'the working tree or HEAD changed during the run. Run the check again on the state you want to push.'
    }

    $skipped = @($Row | Where-Object { $_.Status -eq 'SKIP' } | ForEach-Object { $_.Step })
    $stamp = [ordered]@{
        tree = $after.Tree
        head = $after.Head
        base = $Context.Base
        parts = @($Context.Covered.Part)
        pester = @($Context.Covered.Pester)
        skipped = $skipped
        kept = @(foreach ($entry in $Context.Kept)
            {
                [ordered]@{ part = $entry.Part; folder = $entry.Folder; commit = $entry.Commit }
            })
        passedAt = [System.TimeProvider]::System.GetUtcNow().ToString('o')
        steps = @(foreach ($entry in $Row) { [ordered]@{ step = $entry.Step; status = $entry.Status } })
    }
    $path = Get-LocalCheckStampPath -GitDirectory $after.GitDirectory -Commit $after.Head
    $folder = Split-Path -Parent $path
    $null = New-Item -ItemType Directory -Path $folder -Force
    [System.IO.File]::WriteAllText($path, ($stamp | ConvertTo-Json -Depth 4))
    Get-ChildItem -LiteralPath $folder -Filter '*.json' -File | Sort-Object -Property LastWriteTimeUtc -Descending |
        Select-Object -Skip $script:StampsKept | Remove-Item -Force -ErrorAction Continue

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("Stamp written: $path")
    if ($skipped.Count -gt 0)
    {
        $lines.Add("Skipped, so name it in the pull request: $($skipped -join ', ').")
    }
    $missing = Get-LocalCheckStampGap -Definition $Context.Definition -Root $root -Stamp $stamp -Base $Context.Base
    if ($missing)
    {
        $lines.Add("The run does not cover the change yet. Missing: $missing.")
    }

    return [pscustomobject]@{ Written = $true; Message = $lines -join "`n" }
}

function Get-LocalCheckStampGap
{
    <#
    .SYNOPSIS
    The parts and Pester folders that the change from the base to the commit of a stamp needs and the run did not have, as one phrase, or an empty text.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Definition,

        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject]$Stamp,

        [Parameter(Mandatory)]
        [string]$Base
    )

    $needed = Get-LocalCheckNeededPart -Definition $Definition -Root $Root -Head $Stamp.head -Base $Base
    $part = @(Get-LocalCheckMissingPart -Definition $Definition -Part @($Stamp.parts) -Needed $needed.Part)
    $folder = @(Get-LocalCheckMissingFolder -Folders @($Stamp.pester) -Needed $needed.Pester)
    if ($part.Count -eq 0 -and $folder.Count -eq 0)
    {
        return ''
    }

    return "$(Format-LocalCheckScope -Part $part -Folders $folder) ($($needed.Source))"
}

function Get-LocalCheckStamp
{
    <#
    .SYNOPSIS
    The stamp of a commit, or $null when the local check has not passed on it or the file is no stamp.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with tree, head, base, parts, pester, skipped, kept, each with part, folder and commit, passedAt, a DateTimeOffset, and steps, each with step and status.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Commit
    )

    $path = Get-LocalCheckStampPath -Root $Root -Commit $Commit
    if (-not (Test-Path -LiteralPath $path -PathType Leaf))
    {
        return $null
    }
    try
    {
        $stamp = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -DateKind Offset
    }
    catch [System.ArgumentException]
    {
        return $null
    }
    foreach ($name in $script:StampKey)
    {
        if ($null -eq $stamp -or -not $stamp.PSObject.Properties[$name])
        {
            return $null
        }
    }
    if ($stamp.head -ne $Commit -or $stamp.passedAt -isnot [System.DateTimeOffset])
    {
        return $null
    }

    return $stamp
}

Export-ModuleMember -Function Get-LocalCheckStampPath, Get-LocalCheckState, Remove-LocalCheckStamp,
Write-LocalCheckStamp, Get-LocalCheckStampGap, Get-LocalCheckStamp
