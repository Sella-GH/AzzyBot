# What still speaks against the merge of a pull request, judged for its head commit, once or until waiting cannot change it.
# It only reads: PullRequestRead.psm1 and PullRequestWorkflow.psm1 get the answers, and scripts/Test-PullRequestReady.ps1 is the command line.
# docs/000-handbook/060-code-review.md#knowing-when-the-review-is-done describes the use.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PullRequestRead.psm1')
Import-Module (Join-Path $PSScriptRoot 'PullRequestWorkflow.psm1')

$script:PassedConclusion = @('success', 'neutral', 'skipped')
$script:LocalCheckContext = 'local-check'
$script:PauseSeconds = 30
# This many failed reads in a row end a wait, and a single one does not
$script:FailureLimit = 3

# A function of its own, so that a test can move the clock
function Get-UtcNow
{
    [CmdletBinding()]
    [OutputType([System.DateTimeOffset])]
    param()

    return [System.TimeProvider]::System.GetUtcNow()
}

# Pending is a reason that waiting can remove
function ConvertTo-Reason
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Text, [switch]$Pending)

    # A name from GitHub can hold a line break, and each reason is one line
    return [pscustomobject]@{ Text = $Text -replace '[\r\n]+', ' '; Pending = $Pending.IsPresent }
}

function Get-StateReason
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([pscustomobject]$PullRequestState)

    $open = $PullRequestState.State -ceq 'open'
    if (-not $open)
    {
        $how = $PullRequestState.Merged ? 'merged' : 'closed'
        ConvertTo-Reason "the pull request is not open, it is $how"
    }
    if ($PullRequestState.Draft)
    {
        ConvertTo-Reason 'the pull request is a draft'
    }
    # GitHub works this out only when somebody asks, and never for a closed pull request
    if ($open -and $null -eq $PullRequestState.Mergeable)
    {
        ConvertTo-Reason 'GitHub does not know yet whether the pull request has a merge conflict' -Pending
    }
    elseif ($open -and -not $PullRequestState.Mergeable)
    {
        ConvertTo-Reason 'the pull request has a merge conflict'
    }
}

function Get-CheckRunReason
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowEmptyCollection()] [object[]]$CheckRun, [switch]$WithoutCheckRuns)

    # A workflow needs a moment after a push until its run is there
    if ($CheckRun.Count -eq 0 -and -not $WithoutCheckRuns)
    {
        $hint = 'Where its workflows leave this pull request out, use -WithoutCheckRuns'
        ConvertTo-Reason "the head has no check run. $hint" -Pending
    }
    foreach ($run in $CheckRun | Sort-Object -Property Name -Culture 'en-US')
    {
        if ($run.Status -cne 'completed')
        {
            ConvertTo-Reason "the check run '$($run.Name)' has not completed, its status is $($run.Status)" -Pending
        }
        elseif ($run.Conclusion -cnotin $script:PassedConclusion)
        {
            ConvertTo-Reason "the check run '$($run.Name)' ended with $($run.Conclusion)"
        }
    }
}

function Get-CommitStatusReason
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowEmptyCollection()] [object[]]$CommitStatus, [switch]$WithoutLocalCheck)

    $hint = 'Post it with: pwsh scripts/Invoke-LocalCheck.ps1 -PostStatus'
    $posted = $false
    foreach ($status in $CommitStatus | Sort-Object -Property Context -Culture 'en-US')
    {
        $local = -not $WithoutLocalCheck -and $status.Context -eq $script:LocalCheckContext
        $posted = $posted -or $local
        if ($status.State -ceq 'success')
        {
            continue
        }
        $text = "the commit status '$($status.Context)' is $($status.State)"
        if ($local)
        {
            $text = "$text. $hint"
        }
        ConvertTo-Reason $text -Pending:($status.State -ceq 'pending')
    }
    # Waiting does not post it, so it is never pending
    if (-not $WithoutLocalCheck -and -not $posted)
    {
        ConvertTo-Reason "the commit status '$script:LocalCheckContext' is missing. $hint"
    }
}

function Get-CodexReviewReason
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowNull()] [pscustomobject]$Review)

    if ($null -eq $Review)
    {
        $hint = 'comment `@codex review` after a push'
        return ConvertTo-Reason "the Codex review of the head has not started, $hint" -Pending
    }
    if ($Review.Status -ceq 'running')
    {
        return ConvertTo-Reason 'the Codex review of the head is running' -Pending
    }
    if ($Review.Status -ceq 'failed')
    {
        # The state stays failed until the new review starts
        if ($Review.RequestedAgain)
        {
            return ConvertTo-Reason 'the Codex review of the head failed, and the new one has not started' -Pending
        }
        return ConvertTo-Reason 'the Codex review of the head failed, comment `@codex review` to ask for it again'
    }
    if ($Review.Status -cne 'completed')
    {
        return ConvertTo-Reason "the Codex review of the head has an unknown or missing status: '$($Review.Status)'"
    }
    if ($Review.HasAnyFindings -isnot [bool] -or $Review.HasUnresolvedFindings -isnot [bool])
    {
        return ConvertTo-Reason 'the state of the Codex review does not say whether findings are open'
    }
    if ($Review.HasUnresolvedFindings)
    {
        $note = 'Whether answered findings are enough is a decision of a person'
        return ConvertTo-Reason "the Codex review of the head has open findings. $note"
    }
}

function Get-ReviewThreadReason
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([pscustomobject[]]$Thread = @())

    if ($Thread.Count -gt 0)
    {
        $hint = 'Fix or answer each one, then mark it as resolved'
        return ConvertTo-Reason "review findings that are not resolved: $($Thread.Count). ${hint}: $($Thread.Place -join ', ')"
    }
}

function Get-PullRequestReadiness
{
    <#
    .SYNOPSIS
    The head commit of a pull request and every reason that speaks against its merge, read once.
    .DESCRIPTION
    Throws when an answer cannot be read, so that a failure is never an empty list of reasons.
    The head is read again at the end, and when it moved, that is the only reason.
    The review of Codex is not needed for a pull request that a bot opened, and a check run not where no workflow starts for a pull request.
    An open finding counts in each of these cases, whoever wrote it and whichever commit it is for.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Head, the commit that was judged, and Reason, a list of objects with Text and Pending, which is true where waiting can remove the reason.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [int]$PullRequestNumber,

        [Parameter(Mandatory)]
        [string]$Path,

        [switch]$WithoutCheckRuns,

        [switch]$WithoutCodex,

        [switch]$WithoutLocalCheck
    )

    $pullRequest = @{ Repository = $Repository; PullRequestNumber = $PullRequestNumber; Path = $Path }
    $before = Get-PullRequestState @pullRequest
    $commit = @{ Repository = $Repository; Commit = $before.Head; Path = $Path }
    $runs = @(Get-LatestCheckRun @commit)
    $noneExpected = $WithoutCheckRuns.IsPresent
    if (-not $noneExpected -and $runs.Count -eq 0)
    {
        $noneExpected = -not (Test-PullRequestWorkflow @commit -BaseBranch $before.BaseBranch)
    }
    $reasons = @(
        Get-CheckRunReason -CheckRun $runs -WithoutCheckRuns:$noneExpected
        Get-CommitStatusReason -CommitStatus @(Get-LatestCommitStatus @commit) -WithoutLocalCheck:$WithoutLocalCheck
        if (-not $WithoutCodex -and $before.AuthorType -cne 'Bot')
        {
            Get-CodexReviewReason -Review (Get-CodexReviewState @commit -PullRequestNumber $PullRequestNumber)
        }
        # After the state of the review, so that a finding that it just brought is read too
        Get-ReviewThreadReason -Thread @(Get-OpenReviewThread @pullRequest)
    )

    $after = Get-PullRequestState @pullRequest
    if ($after.Head -cne $before.Head)
    {
        $reasons = @(ConvertTo-Reason "the head moved to $($after.Head) during the reading" -Pending)
    }
    else
    {
        $reasons = @(Get-StateReason -PullRequestState $after) + $reasons
    }

    return [pscustomobject]@{ Head = $before.Head; Reason = $reasons }
}

function Wait-PullRequestReadiness
{
    <#
    .SYNOPSIS
    Reads the readiness every 30 seconds until no reason is left or one is final, at most for TimeoutMinutes.
    .DESCRIPTION
    A single failed read is repeated, and three in a row throw the last error.
    The time limit ends the wait with the reasons of the last read that succeeded, and throws when none did.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Head and Reason, as Get-PullRequestReadiness returns them.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [int]$PullRequestNumber,

        [Parameter(Mandatory)]
        [string]$Path,

        [switch]$WithoutCheckRuns,

        [switch]$WithoutCodex,

        [switch]$WithoutLocalCheck,

        [ValidateRange(1, 1440)]
        [int]$TimeoutMinutes = 15
    )

    $read = @{
        Repository = $Repository
        PullRequestNumber = $PullRequestNumber
        Path = $Path
        WithoutCheckRuns = $WithoutCheckRuns
        WithoutCodex = $WithoutCodex
        WithoutLocalCheck = $WithoutLocalCheck
    }
    $deadline = (Get-UtcNow).AddMinutes($TimeoutMinutes)
    $result = $null
    $failure = $null
    $failures = 0
    $shown = ''
    while ($true)
    {
        try
        {
            $result = Get-PullRequestReadiness @read
            $failures = 0
            $reasons = @($result.Reason)
            $final = @($reasons | Where-Object { -not $_.Pending })
            if ($reasons.Count -eq 0 -or $final.Count -gt 0)
            {
                return $result
            }
            $waiting = @(foreach ($reason in $reasons) { $reason.Text }) -join ', '
            if ($waiting -cne $shown)
            {
                Write-Host "pull-request-ready: waiting, because $waiting"
                $shown = $waiting
            }
        }
        catch [System.InvalidOperationException], [System.ArgumentException], [System.ComponentModel.Win32Exception]
        {
            # gh that fails or cannot be started, and an answer that cannot be read
            $failure = $_
            $failures++
            if ($failures -ge $script:FailureLimit)
            {
                throw
            }
            Write-Host "pull-request-ready: a read failed and is repeated: $($_.Exception.Message)"
        }
        if ((Get-UtcNow) -ge $deadline)
        {
            if ($null -eq $result)
            {
                throw $failure
            }
            return $result
        }
        Start-Sleep -Seconds $script:PauseSeconds
    }
}

Export-ModuleMember -Function Get-PullRequestReadiness, Wait-PullRequestReadiness
