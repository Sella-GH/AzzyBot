# The commit status local-check that -PostStatus posts on the head of a pull request, after the checks of the text of that pull request.
# docs/500-operations/030-local-check.md#the-status describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GhCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitBase.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitOrigin.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckStamp.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckStorage.psm1')

$script:StatusContext = 'local-check'

# GitHub refuses a longer description
$script:DescriptionLength = 140

# A plain list and no Join-Path, so that the test graph does not run the tests of this module for each change to a check
$script:TextCheck = @('Test-Attribution.ps1', 'Test-DocumentationCoverage.ps1', 'Test-FrameworkFirst.ps1', 'Test-TitleLength.ps1')

function Get-OpenPullRequest
{
    <#
    .SYNOPSIS
    The open pull request of a branch of the repository itself.
    .DESCRIPTION
    The result is $null when the branch has none.
    Several of them, with different bases, throw with their numbers, because one status would count for all, and a gh that fails throws with its error.
    The REST list gives the login of a bot as dependabot[bot], which the checks of the text compare, where gh pr view prints another form.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Number, Title, Body, Login of the author, BaseRef and BaseCommit, the name and the commit of the base, and Head, the commit of the head.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [string]$Branch
    )

    $query = "repos/$Repository/pulls?state=open&per_page=100&head=$([uri]::EscapeDataString("$($Repository.Split('/')[0]):$Branch"))"
    $result = Invoke-Gh -Path $Root -ArgumentList @('api', $query)
    if ($result.ExitCode -ne 0)
    {
        throw [System.InvalidOperationException]::new("gh api failed (exit code $($result.ExitCode)): $($result.Error)")
    }
    $open = @($result.Output | ConvertFrom-Json)
    if ($open.Count -eq 0)
    {
        return $null
    }
    if ($open.Count -gt 1)
    {
        $list = @(foreach ($entry in $open) { "$($entry.number) into $($entry.base.ref)" }) -join ', '
        throw [System.InvalidOperationException]::new("the branch $Branch has $($open.Count) open pull requests: $list. The status counts for every one of them, but the run compared with one base only. Close the others first.")
    }
    $found = $open[0]

    return [pscustomobject]@{
        Number = $found.number
        Title = $found.title
        Body = "$($found.body)"
        Login = $found.user.login
        BaseRef = $found.base.ref
        BaseCommit = $found.base.sha
        Head = $found.head.sha
    }
}

function Format-StatusDescription
{
    <#
    .SYNOPSIS
    The description of the commit status: when the check passed, the branch that it compared with, the steps that it skipped, the parts with a result of an earlier run and all parts, cut to the 140 characters that GitHub allows.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Stamp
    )

    $passedAt = ([System.DateTimeOffset]$Stamp.passedAt).ToUniversalTime().ToString(
        "yyyy-MM-dd HH:mm'Z'", [cultureinfo]::InvariantCulture)
    $skipped = @($Stamp.skipped).Count -gt 0 ? ". Skipped: $(@($Stamp.skipped) -join ', ')" : ''
    $keptPart = @(foreach ($entry in $Stamp.kept) { $entry.part }) | Select-Object -Unique
    $kept = @($keptPart).Count -gt 0 ? ". Kept from earlier runs: $(@($keptPart) -join ', ')" : ''
    $parts = @($Stamp.parts).Count -gt 0 ? ". Parts: $(@($Stamp.parts) -join ', ')" : ''
    $description = "Passed at $passedAt against $($Stamp.base)$skipped$kept$parts"
    if ($description.Length -gt $script:DescriptionLength)
    {
        return "$($description.Substring(0, $script:DescriptionLength - 3))..."
    }

    return $description
}

function Get-PullRequestTextProblem
{
    <#
    .SYNOPSIS
    Runs the checks of the pull request text for an open pull request and returns the name, the exit code and the end of the log of each one that fails.
    .DESCRIPTION
    The checks take the text from environment variables, because an argument of pwsh -File that starts with a hyphen would read as a parameter.
    ScriptRoot is the repository whose scripts/ holds them, for a caller that starts no script of the repository in Root.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject]$PullRequest,

        [Parameter(Mandatory)]
        [string]$LogDirectory,

        [string]$ScriptRoot = $Root
    )

    $environment = @{
        PR_TITLE = $PullRequest.Title
        PR_BODY = $PullRequest.Body
        PR_AUTHOR = $PullRequest.Login
        PR_NUMBER = "$($PullRequest.Number)"
        PR_CHECK_ROOT = $Root
    }
    $range = @('--base', $PullRequest.BaseCommit, '--head', $PullRequest.Head)
    $problems = foreach ($name in $script:TextCheck)
    {
        $script = Join-Path $ScriptRoot "scripts/$name"
        $log = Join-Path $LogDirectory "$name.log"
        $check = @('-NoProfile', '-NonInteractive', '-File', $script) + $range
        $code = Invoke-Logged $log (Get-PowerShellPath) $check -Environment $environment
        if ($code -ne 0)
        {
            "$name failed (exit code $code). Log: $log`n$((Get-Content -LiteralPath $log -Tail 12) -join "`n")"
            continue
        }
        Write-Host "${name}: PASS"
    }

    return [string[]]@($problems)
}

function Send-LocalCheckStatus
{
    <#
    .SYNOPSIS
    Posts the successful commit status local-check on the commit of a stamp, and returns its description. Throws when GitHub refuses it.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [pscustomobject]$Stamp
    )

    $description = Format-StatusDescription -Stamp $Stamp
    $post = Invoke-Gh -Path $Root -ArgumentList @(
        'api', '--method', 'POST', "repos/$Repository/statuses/$($Stamp.head)", '-f', 'state=success',
        '-f', "context=$script:StatusContext", '-f', "description=$description")
    if ($post.ExitCode -ne 0)
    {
        throw [System.InvalidOperationException]::new("gh api failed (exit code $($post.ExitCode)): $($post.Error)")
    }

    return $description
}

function Invoke-LocalCheckPostStatus
{
    <#
    .SYNOPSIS
    Posts the commit status local-check on HEAD from the stamp of the local check, without running the check again, and returns the exit code.
    .DESCRIPTION
    It refuses with exit code 1 and the reason when the working tree is not clean, when HEAD has no stamp, when HEAD is not the head of an open pull request of the branch,
    when the run compared the change with another branch than the base of that pull request or did not cover the change against it, and when a check of the text of the pull request fails.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Definition,

        [Parameter(Mandatory)]
        [string]$Root
    )

    if (-not (Test-GitRemote -Path $Root))
    {
        return Write-LocalCheckRefusal 'No status posted: the repository has no remote, so there is no pull request to post a status on.'
    }
    $state = Get-LocalCheckState -Root $Root
    if (-not $state.Head)
    {
        return Write-LocalCheckRefusal 'No status posted: the repository has no commit.'
    }
    if (-not $state.Clean)
    {
        return Write-LocalCheckRefusal 'No status posted: the working tree holds uncommitted changes. Commit them, run the local check and push again.'
    }
    $short = $state.Head.Substring(0, 12)
    $stamp = Get-LocalCheckStamp -Root $Root -Commit $state.Head
    if (-not $stamp)
    {
        return Write-LocalCheckRefusal "No status posted: the local check has not passed on commit $short. Run it first."
    }

    $branch = Get-GitCurrentBranch -Path $Root
    if (-not $branch)
    {
        return Write-LocalCheckRefusal 'No status posted: HEAD is detached. Check out the branch of the pull request.'
    }
    $repository = Get-OriginRepository -Root $Root
    if (-not $repository)
    {
        return Write-LocalCheckRefusal 'No status posted: the remote origin is no repository on GitHub.'
    }
    if (-not (Find-Gh))
    {
        return Write-LocalCheckRefusal 'No status posted: gh is not installed.'
    }
    try
    {
        $pullRequest = Get-OpenPullRequest -Root $Root -Repository $repository -Branch $branch
    }
    catch [System.InvalidOperationException], [System.ArgumentException], [System.ComponentModel.Win32Exception]
    {
        # A refusal of GitHub, an answer that is no JSON and a gh that cannot be started end -PostStatus like every other reason
        return Write-LocalCheckRefusal "No status posted: $($_.Exception.Message)"
    }
    if (-not $pullRequest)
    {
        return Write-LocalCheckRefusal "No status posted: the branch $branch has no open pull request in $repository. Push it and open one first."
    }
    if ($pullRequest.Head -ne $state.Head)
    {
        return Write-LocalCheckRefusal "No status posted: the head of pull request $($pullRequest.Number) is $("$($pullRequest.Head)".Substring(0, 12)), not $short. Push the commit that was checked."
    }

    # The base of the pull request must be in the clone, for the change that the run has to cover and for the checks of the text
    $fetch = Invoke-Git -Path $Root -ArgumentList @('fetch', '--quiet', 'origin') -OnFailure Result -NoPrompt
    if ($fetch.ExitCode -ne 0)
    {
        return Write-LocalCheckRefusal "No status posted: git fetch failed (exit code $($fetch.ExitCode)): $($fetch.Error.Trim())"
    }
    # The conventions check and the documentation coverage looked only at the change against the base of the run
    if ($stamp.base -cne $pullRequest.BaseRef)
    {
        return Write-LocalCheckRefusal "No status posted: the run compared the change with origin/$($stamp.base), but pull request $($pullRequest.Number) targets $($pullRequest.BaseRef). Run the local check again with -Base $($pullRequest.BaseRef)."
    }
    $gap = Get-LocalCheckStampGap -Definition $Definition -Root $Root -Stamp $stamp -Base $pullRequest.BaseRef
    if ($gap)
    {
        return Write-LocalCheckRefusal "No status posted: the run does not cover the change. Missing: $gap. Run the local check again without -Part, with -Base $($pullRequest.BaseRef)."
    }
    $logDirectory = New-LocalCheckLogDirectory -Name $Definition.Name
    $problems = @(Get-PullRequestTextProblem -Root $Root -PullRequest $pullRequest -LogDirectory $logDirectory)
    if ($problems.Count -gt 0)
    {
        return Write-LocalCheckRefusal "No status posted: $($problems -join "`n")"
    }

    try
    {
        $description = Send-LocalCheckStatus -Root $Root -Repository $repository -Stamp $stamp
    }
    catch [System.InvalidOperationException]
    {
        return Write-LocalCheckRefusal "No status posted: $($_.Exception.Message)"
    }

    Write-Host "Status $script:StatusContext posted on commit $short of ${repository}: $description"
    return 0
}

Export-ModuleMember -Function Get-OpenPullRequest, Format-StatusDescription, Get-PullRequestTextProblem,
Send-LocalCheckStatus, Invoke-LocalCheckPostStatus
