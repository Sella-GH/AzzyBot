#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Runs the checks of the repository in named parts: the general ones, and those that scripts/LocalCheckProject.psm1 adds for this project.

.DESCRIPTION
Without -Part a run takes the parts that the change against origin/<Base> needs, and of the tests of the scripts only the folders that the change reaches.
In a repository without a remote the change is that against the local branch <Base>, and on that branch itself every part runs that does not wait for its name.
After an earlier run on the branch, also a failed one, it repeats only the parts and folders that did not pass or that the commits since then touch, and it lists what it keeps.
The secret scan, the checks of the documents and of the conventions and the look for files that the run left behind belong to no part and always run.
Every step runs, also after a failure, and the table at the end shows each one as PASS, FAIL or SKIP.
A passed run on a clean working tree writes a stamp for the commit, and -Push then pushes the branch.
Exit code 0 when no step failed, and 1 when one did or when -Push or -PostStatus could not do its work.
It checks the repository that it lies in, and refuses to start from a folder of another one.
docs/500-operations/030-local-check.md describes the parts, the steps, the stamp and the project module, and docs/500-operations/100-repeat-of-the-local-check.md what a run keeps.

.PARAMETER Part
Runs these parts, as a list without spaces such as -Part docs,shell, because pwsh -File passes the list as one string.
The name auto stands for the parts that the change needs, and all for every part that does not wait for its name.
A part brings the parts that it needs.
A named part always runs, whatever an earlier run said about it.

.PARAMETER Base
The branch that the pull request targets, main by default.
For a layer of stacked pull requests it is the branch below, so that the change is judged without the code of the lower layers.

.PARAMETER Strict
A skipped step fails the run.

.PARAMETER Full
Keeps no result of an earlier run, so everything runs that -Part chooses.

.PARAMETER Push
After a passed run that wrote a stamp, pushes the checked commit to the current branch on origin and sets its upstream.
The branch that -Base names and the default branch of origin are refused before the first step, and so is a branch on origin with commits that this branch never held.
The push replaces the branch on origin only while it is at the commit that origin/<branch> named in this clone when the run started, so a rebased branch is pushed and a branch that someone else pushed to is not.
A repository without a remote is refused.

.PARAMETER PostStatus
Runs no step.
Checks the text of the open pull request of the branch and posts the commit status local-check on its head, from the stamp of the run on that commit.
A repository without a remote is refused.

.EXAMPLE
pwsh scripts/Invoke-LocalCheck.ps1 -Push

.EXAMPLE
pwsh scripts/Invoke-LocalCheck.ps1 -Full

.EXAMPLE
pwsh scripts/Invoke-LocalCheck.ps1 -Part all -Strict

.EXAMPLE
pwsh scripts/Invoke-LocalCheck.ps1 -PostStatus
#>
# pwsh -File splits -Part docs, shell into 'docs,' and 'shell', and no parameter may take the second by its position
[CmdletBinding(DefaultParameterSetName = 'Run', PositionalBinding = $false)]
param(
    [Parameter(ParameterSetName = 'Run')]
    [string[]]$Part = @('auto'),

    [Parameter(ParameterSetName = 'Run')]
    [string]$Base = 'main',

    [Parameter(ParameterSetName = 'Run')]
    [switch]$Strict,

    [Parameter(ParameterSetName = 'Run')]
    [switch]$Full,

    [Parameter(ParameterSetName = 'Run')]
    [switch]$Push,

    [Parameter(Mandatory, ParameterSetName = 'Status')]
    [switch]$PostStatus
)

# This stands first because the runtime reads the limit once, when the process runs its first pattern.
# A pattern that a text from outside keeps busy for longer then ends with an error, so the run fails and never passes.
[System.AppContext]::SetData('REGEX_DEFAULT_MATCH_TIMEOUT', [timespan]::FromSeconds(1))
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Not a validation attribute of the parameter, which runs its pattern before the script sets that limit
if ($Base -notmatch '^[A-Za-z0-9._/-]+\z')
{
    $message = "Nothing was checked: -Base takes the name of a branch of letters, digits, dots, underscores, slashes and hyphens, not '$Base'."
    Write-Host $message -ForegroundColor Red
    exit 1
}

$root = Split-Path -Parent $PSScriptRoot

# A second run in one session must read the scripts again, and -Force reloads only the module that it names and not those that this one imports
Get-Module -All | Where-Object { $_.Path -and (Split-Path -Parent $_.Path) -eq $PSScriptRoot } | Remove-Module -Force

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckDefinition.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckLocation.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckParts.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckPush.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckRepeat.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckRun.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckStamp.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckStatus.psm1')

$other = Get-LocalCheckOtherRepository -Root $root
if ($other)
{
    $message = "Nothing was checked: this script checks the repository $root, but the current folder belongs to $other. Run the script of the repository that you want to check from its own folder."
    Write-Host $message -ForegroundColor Red
    exit 1
}

$definition = Get-LocalCheckDefinition -Root $root
if ($PostStatus)
{
    [int]$code = Invoke-LocalCheckPostStatus -Definition $definition -Root $root
    exit $code
}

$before = Get-LocalCheckState -Root $root
if ($Push)
{
    $lease = Get-LocalCheckPushLease -Root $root
    $problem = Get-LocalCheckPushProblem -Root $root -Lease $lease -Base $Base
    if ($problem)
    {
        [int]$code = Write-LocalCheckRefusal "Not pushed: $problem"
        exit $code
    }
}
$request = Resolve-LocalCheckRequest -Definition $definition -Root $root -Head $before.Head -Base $Base -Part $Part
$repeatRequest = @{ Definition = $definition; Root = $root; Base = $Base; Request = $request; StateBefore = $before }
$repeat = Get-LocalCheckRepeat @repeatRequest -Strict:$Strict -Full:$Full
Write-Host "Parts: $($repeat.Part.Count -gt 0 ? $repeat.Part -join ', ' : 'none') ($($request.Source))"
Format-LocalCheckRepeat -Repeat $repeat | Write-Host
if ($repeat.Pester.Count -gt 0 -and 'tests/scripts' -notin $repeat.Pester)
{
    Write-Host "Pester folders: $($repeat.Pester -join ', ')"
}
if ('linux' -in $repeat.Part -and $null -ne $repeat.Linux -and
    ($repeat.Linux -join ',') -cne ($repeat.Pester -join ','))
{
    Write-Host "Pester folders on Linux: $($repeat.Linux.Count -gt 0 ? $repeat.Linux -join ', ' : 'none')"
}

$contextRequest = @{
    Definition = $definition
    Root = $root
    Base = $Base
    Part = $request.Part
    PesterFolder = $request.Pester
    Repeat = $repeat
}
$context = New-LocalCheckContext @contextRequest
Remove-LocalCheckStamp -GitDirectory $before.GitDirectory -Commit $before.Head
Clear-LocalCheckRepeat -Context $context -StateBefore $before -Repeat $repeat
$ended = $false
try
{
    $rows = @(Invoke-LocalCheckRun -Context $context)
    $ended = $true
}
catch
{
    $ended = $true
    throw
}
finally
{
    # A cancelled run, an exit in an action and a break to a label pass every catch, and the last two would end the run with the exit code 0
    if (-not $ended)
    {
        Remove-LocalCheckStamp -GitDirectory $before.GitDirectory -Commit $before.Head
        # Stopping of $PSCmdlet is false inside a finally, also in a cancelled run
        $reason = if ($PSCmdlet.PipelineStopToken.IsCancellationRequested)
        {
            'the run was cancelled before the last step ended, for example with Ctrl+C or by the time limit of a job.'
        }
        else
        {
            'the last step ended the whole run with exit or with a break to a label. An action returns its result instead.'
        }
        Write-Host "Local check FAILED: $reason"
        # After Ctrl+C a process that runs only this script ignores the code of exit and would end with 0.
        # A session in which somebody started the script has to stay open, because its window shows the reason.
        if ([System.Environment]::GetCommandLineArgs() -like '*Invoke-LocalCheck.ps1*')
        {
            $Host.SetShouldExit(1)
        }
        exit 1
    }
}

# Before the table, so that the results of a failed run are saved too
Save-LocalCheckRepeat -Context $context -StateBefore $before -Repeat $repeat -Row $rows
$rows = @($repeat.KeptRow) + $rows
$rows | Format-Table -Property Step, Status, Seconds, Detail -AutoSize -Wrap | Out-String | Write-Host
$failed = @(Get-LocalCheckFailure -Row $rows -Strict:$Strict)
if ($failed.Count -gt 0)
{
    # A run in another worktree can have written a stamp for the same commit in the meantime
    Remove-LocalCheckStamp -GitDirectory $before.GitDirectory -Commit $before.Head
    Write-Host "Local check FAILED: $($failed.Count) step(s): $($failed.Step -join ', ')."
    exit 1
}
$skipped = @($rows | Where-Object { $_.Status -eq 'SKIP' })
Write-Host ($skipped.Count -gt 0 ?
    "Local check OK, but $($skipped.Count) step(s) did not run: $($skipped.Step -join ', ')." : 'Local check OK.')
$stamp = Write-LocalCheckStamp -Context $context -StateBefore $before -Row $rows
Write-Host $stamp.Message
if ($Push)
{
    if (-not $stamp.Written)
    {
        [int]$code = Write-LocalCheckRefusal 'Not pushed: the run wrote no stamp.'
        exit $code
    }
    [int]$code = Invoke-LocalCheckPush -Root $root -Lease $lease -Commit $before.Head
    exit $code
}
exit 0
