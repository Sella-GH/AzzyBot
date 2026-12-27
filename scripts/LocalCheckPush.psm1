# The push of -Push: the checked commit goes to the current branch on origin after a passed run, with a lease on the head of origin/<branch> that the run saw at its start.
# docs/500-operations/030-local-check.md#the-push describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitBase.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')

# The newest entries of the reflog of a branch, as many as a command line of Windows takes
$script:ReflogEntries = 500

function Get-LocalCheckPushLease
{
    <#
    .SYNOPSIS
    The lease of a push, read from this clone: what the push later expects on origin.
    .DESCRIPTION
    The run reads the lease before its first step, so a fetch in the background during the run does not move it.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Branch, empty for a detached HEAD, and RemoteHead, the commit of origin/<branch>.
    RemoteHead is empty when the clone has no origin/<branch>, which the push takes as a branch that origin must not hold yet.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $branch = Get-GitCurrentBranch -Path $Root
    $remoteHead = ''
    if ($branch)
    {
        $remoteHead = "$(@(Invoke-Git -Path $Root -ArgumentList @('rev-parse', '--verify', '--quiet', "refs/remotes/origin/$branch") -OnFailure Null) | Select-Object -First 1)"
    }

    return [pscustomobject]@{ Branch = $branch; RemoteHead = $remoteHead }
}

function Test-KnownRemoteHead
{
    <#
    .SYNOPSIS
    Whether the current branch holds the commit of origin/<branch> or held it before, by the reflog of the branch.
    .DESCRIPTION
    A commit that the branch never held came from someone else or from another clone, and a fetch alone brought it here.
    This is the rule of git push --force-if-includes, which has no effect next to a lease that names a commit.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject]$Lease
    )

    $ancestry = @('merge-base', '--is-ancestor', $Lease.RemoteHead, 'HEAD')
    if ((Invoke-Git -Path $Root -ArgumentList $ancestry -OnFailure Result).ExitCode -eq 0)
    {
        return $true
    }
    $reflog = @('rev-list', '--walk-reflogs', "refs/heads/$($Lease.Branch)")
    $entries = @(Invoke-Git -Path $Root -ArgumentList $reflog -OnFailure Null |
            Where-Object { $_ } | Select-Object -Unique -First $script:ReflogEntries)
    if ($entries.Count -eq 0)
    {
        return $false
    }
    $search = @('rev-list', '--max-count=1', $Lease.RemoteHead, '--not') + $entries
    $unknown = Invoke-Git -Path $Root -ArgumentList $search -OnFailure Result

    return $unknown.ExitCode -eq 0 -and -not $unknown.Output.Trim()
}

function Get-LocalCheckPushProblem
{
    <#
    .SYNOPSIS
    Why the branch of a lease must not be pushed, or an empty text.
    .DESCRIPTION
    The run asks before its first step, so that a push that cannot happen does not cost a whole run.
    A repository without a remote, a detached HEAD, the base branch, the default branch of origin and a branch on origin with commits that this branch never held are refused.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject]$Lease,

        [Parameter(Mandatory)]
        [string]$Base
    )

    if (-not (Test-GitRemote -Path $Root))
    {
        return 'the repository has no remote, so there is nothing to push to. Run the check without -Push.'
    }
    if (-not $Lease.Branch)
    {
        return 'HEAD is detached. Check out the branch to push, then run the check again.'
    }
    if ($Lease.Branch -eq $Base)
    {
        return "$($Lease.Branch) is the branch that the change is compared with. Commit on a branch of its own and open a pull request."
    }
    if ($Lease.RemoteHead -and -not (Test-KnownRemoteHead -Root $Root -Lease $Lease))
    {
        return "origin/$($Lease.Branch) is at $($Lease.RemoteHead.Substring(0, 12)), which this branch never held, so the push would delete commits of someone else or of another clone. Look at them with git log HEAD..origin/$($Lease.Branch), take them over with a rebase or a merge, then run the check again."
    }
    $question = @('ls-remote', '--symref', 'origin', 'HEAD')
    $remote = Invoke-Git -Path $Root -ArgumentList $question -OnFailure Result -NoPrompt
    if ($remote.ExitCode -ne 0)
    {
        return "origin did not name its default branch (exit code $($remote.ExitCode)): $($remote.Error.Trim())"
    }
    if ($remote.Output -match '(?m)^ref: refs/heads/(\S+)\s+HEAD\s*$' -and $Matches[1] -eq $Lease.Branch)
    {
        return "$($Lease.Branch) is the default branch of origin. Commit on a branch of its own and open a pull request."
    }

    return ''
}

function Invoke-LocalCheckPush
{
    <#
    .SYNOPSIS
    Pushes the checked commit to the current branch on origin, sets the upstream of the branch and returns the exit code.
    .DESCRIPTION
    Both sides of the push are named, and no tag goes along, so neither a commit made after the run nor a setting such as push.default or push.followTags changes what goes where.
    The push replaces the branch on origin only while it still points at the RemoteHead of the lease, so a branch that a rebase rewrote is pushed, and a branch that someone else pushed to since is not.
    Another branch than the lease names, and a push that git rejects or that fails give the exit code 1 with the last lines of git's error.
    Git never asks for a password, so a missing HTTPS login fails at once, although ssh still asks for the passphrase of a key.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject]$Lease,

        [Parameter(Mandatory)]
        [string]$Commit
    )

    $branch = Get-GitCurrentBranch -Path $Root
    if ($branch -cne $Lease.Branch)
    {
        $now = if ($branch) { "$branch is checked out" } else { 'HEAD is detached' }
        return Write-LocalCheckRefusal "Not pushed: the run started on branch '$($Lease.Branch)', but $now now. Run the check again on the branch to push."
    }

    $pushArguments = @('push', '--no-follow-tags', "--force-with-lease=refs/heads/${branch}:$($Lease.RemoteHead)",
        'origin', "${Commit}:refs/heads/$branch")
    $result = Invoke-Git -Path $Root -ArgumentList $pushArguments -OnFailure Result -NoPrompt
    if ($result.ExitCode -ne 0)
    {
        $expected = if ($Lease.RemoteHead) { "still at $($Lease.RemoteHead.Substring(0, 12))" } else { 'without the branch' }
        $tail = (@($result.Lines) | Select-Object -Last 6) -join "`n"
        return Write-LocalCheckRefusal "Not pushed: git push of $branch failed with exit code $($result.ExitCode). The push expected origin $expected, as this clone saw it when the run started. The stamp stays. If someone else pushed to the branch, fetch, look at their commits and take them over, then run the check again.`n$tail"
    }

    Write-Host "Pushed $($Commit.Substring(0, 12)) to $branch on origin."
    # --set-upstream does nothing for a commit as the source, and git branch --set-upstream-to needs origin/<branch> in the clone
    foreach ($setting in @("branch.$branch.remote", 'origin'), @("branch.$branch.merge", "refs/heads/$branch"))
    {
        $set = Invoke-Git -Path $Root -ArgumentList (@('config', '--replace-all') + $setting) -OnFailure Result
        if ($set.ExitCode -ne 0)
        {
            Write-Warning "The upstream of $branch was not set: $($set.Error.Trim())"
        }
    }

    return 0
}

Export-ModuleMember -Function Get-LocalCheckPushLease, Get-LocalCheckPushProblem, Invoke-LocalCheckPush
