# What GitHub answers about a pull request, read with gh: its state, its open review threads, the check runs and commit statuses of a commit and the state of the Codex review.
# An answer that lacks what is read here throws, so that it never counts as a pass.
# docs/000-handbook/060-code-review.md#knowing-when-the-review-is-done describes the state, and PullRequestReady.psm1 judges the answers.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GhCommand.psm1')

# Only the comments of this account count, because anybody can write the line with the state
$script:ReviewerLogin = 'chatgpt-codex-connector[bot]'

# gh fills endCursor for each page after the first one
$script:ThreadQuery = @'
query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) {
      reviewThreads(first: 100, after: $endCursor) {
        totalCount
        pageInfo { hasNextPage endCursor }
        nodes { isResolved path comments(first: 1) { nodes { url } } }
      }
    }
  }
}
'@

function Get-AnswerValue
{
    [CmdletBinding()]
    [OutputType([object])]
    param([object]$InputObject, [string]$Name)

    if ($InputObject -isnot [System.Management.Automation.PSCustomObject] -or
        -not $InputObject.PSObject.Properties[$Name])
    {
        return $null
    }

    return $InputObject.PSObject.Properties[$Name].Value
}

function Assert-AnswerProperty
{
    [CmdletBinding()]
    param([object]$InputObject, [string[]]$PropertyName, [string]$Uri)

    foreach ($property in $PropertyName)
    {
        if ($InputObject -isnot [System.Management.Automation.PSCustomObject] -or
            -not $InputObject.PSObject.Properties[$property])
        {
            throw [System.InvalidOperationException]::new("The answer of gh api $Uri lacks $property.")
        }
    }
}

# Writes each element of every page of a list, where a page that is an object is one element, or with -Single the one object
function Read-GhAnswer
{
    [CmdletBinding()]
    [OutputType([object])]
    param([string]$Path, [string]$Uri, [switch]$Single)

    $option = @(if (-not $Single) { '--paginate', '--slurp' })
    $output = Invoke-GhOrThrow -Path $Path -ArgumentList (@('api') + $option + @($Uri))
    # --slurp gives one array with one element for each page, and a single object is no array
    $start = $Single ? '^\{' : '^\[\s*[\[\{]'
    if ($output -cnotmatch $start)
    {
        throw [System.InvalidOperationException]::new("gh api $Uri returned no readable answer: $output")
    }

    foreach ($page in (ConvertFrom-Json -InputObject $output -NoEnumerate))
    {
        foreach ($element in $page)
        {
            $element
        }
    }
}

function Get-PullRequestState
{
    <#
    .SYNOPSIS
    The state of a pull request, as GitHub has it now.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with State, open or closed, Merged, Draft, Mergeable, which is $null while GitHub does not know it, Head, the commit of the head, BaseBranch, the name of the branch that it goes into, and AuthorType, such as User or Bot.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [int]$PullRequestNumber,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $uri = "repos/$Repository/pulls/$PullRequestNumber"
    $answer = Read-GhAnswer -Path $Path -Uri $uri -Single
    $needed = 'state', 'merged', 'draft', 'mergeable', 'head', 'base', 'user'
    Assert-AnswerProperty -InputObject $answer -PropertyName $needed -Uri $uri
    Assert-AnswerProperty -InputObject $answer.head -PropertyName 'sha' -Uri $uri
    Assert-AnswerProperty -InputObject $answer.base -PropertyName 'ref' -Uri $uri
    Assert-AnswerProperty -InputObject $answer.user -PropertyName 'type' -Uri $uri
    if ($answer.state -cnotin 'open', 'closed' -or $answer.merged -isnot [bool] -or $answer.draft -isnot [bool] -or
        ($null -ne $answer.mergeable -and $answer.mergeable -isnot [bool]) -or
        "$($answer.head.sha)" -cnotmatch '^[0-9a-f]{40}\z' -or -not $answer.base.ref -or -not $answer.user.type)
    {
        throw [System.InvalidOperationException]::new("The answer of gh api $uri has a value of an unknown form.")
    }

    return [pscustomobject]@{
        State = $answer.state
        Merged = $answer.merged
        Draft = $answer.draft
        Mergeable = $answer.mergeable
        Head = $answer.head.sha
        BaseBranch = "$($answer.base.ref)"
        AuthorType = "$($answer.user.type)"
    }
}

function Get-LatestCheckRun
{
    <#
    .SYNOPSIS
    The newest check run of each name and app on a commit, from every page.
    .DESCRIPTION
    An edited text starts a workflow again, and the run before it stays on the commit.
    Throws when the pages hold fewer runs than GitHub counts.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name, Status and Conclusion, one for each name and app.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [string]$Commit,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $uri = "repos/$Repository/commits/$Commit/check-runs?per_page=100"
    # The ids grow with each new run, so the order by id is the order of the starts
    $runs = [System.Collections.Generic.SortedDictionary[long, object]]::new()
    $total = 0
    foreach ($page in Read-GhAnswer -Path $Path -Uri $uri)
    {
        Assert-AnswerProperty -InputObject $page -PropertyName 'total_count', 'check_runs' -Uri $uri
        if ($page.total_count -isnot [long])
        {
            throw [System.InvalidOperationException]::new("The answer of gh api $uri has no count of the check runs.")
        }
        $total = [math]::Max($total, $page.total_count)
        foreach ($run in $page.check_runs)
        {
            Assert-AnswerProperty -InputObject $run -PropertyName 'id', 'name', 'status', 'conclusion', 'app' -Uri $uri
            $runs[[long]$run.id] = $run
        }
    }
    if ($runs.Count -lt $total)
    {
        throw [System.InvalidOperationException]::new("gh api $uri returned $($runs.Count) of $total check runs.")
    }

    $latest = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($run in $runs.Values)
    {
        $latest["$(Get-AnswerValue -InputObject $run.app -Name 'id')/$($run.name)"] = $run
    }
    foreach ($run in $latest.Values)
    {
        [pscustomobject]@{ Name = "$($run.name)"; Status = "$($run.status)"; Conclusion = "$($run.conclusion)" }
    }
}

function Get-LatestCommitStatus
{
    <#
    .SYNOPSIS
    The newest commit status of each context on a commit, from every page.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Context and State, one for each context.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [string]$Commit,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $uri = "repos/$Repository/commits/$Commit/statuses?per_page=100"
    $statuses = [System.Collections.Generic.SortedDictionary[long, object]]::new()
    foreach ($status in Read-GhAnswer -Path $Path -Uri $uri)
    {
        Assert-AnswerProperty -InputObject $status -PropertyName 'id', 'context', 'state' -Uri $uri
        $statuses[[long]$status.id] = $status
    }

    # GitHub does not tell contexts apart by capital letters, and neither does this table
    $latest = @{}
    foreach ($status in $statuses.Values)
    {
        $latest["$($status.context)"] = $status
    }
    foreach ($status in $latest.Values)
    {
        [pscustomobject]@{ Context = "$($status.context)"; State = "$($status.state)" }
    }
}

function Get-CodexReviewState
{
    <#
    .SYNOPSIS
    The state of the Codex review of a commit, or $null when no comment of Codex has one for it.
    .DESCRIPTION
    The state is a hidden line of its summary comment.
    A field that the state lacks is $null, and so is each field when a state does not say which commit it is for.
    A review that is asked for again keeps its old state until the new one starts, so the times of the two comments tell them apart.
    Throws when the line holds no JSON.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status, HasAnyFindings and HasUnresolvedFindings, as the state has them, and RequestedAgain, which is true when a request is newer than the state.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [int]$PullRequestNumber,

        [Parameter(Mandatory)]
        [string]$Commit,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $uri = "repos/$Repository/issues/$PullRequestNumber/comments?per_page=100"
    $found = $null
    $foundAt = [datetime]::MinValue
    $requestedAt = [datetime]::MinValue
    $unreadable = $false
    foreach ($comment in Read-GhAnswer -Path $Path -Uri $uri)
    {
        Assert-AnswerProperty -InputObject $comment -PropertyName 'user', 'body', 'created_at', 'updated_at' -Uri $uri
        if ((Get-AnswerValue -InputObject $comment.user -Name 'login') -cne $script:ReviewerLogin)
        {
            if ("$($comment.body)" -match '(?m)^@codex review\b' -and $comment.created_at -gt $requestedAt)
            {
                $requestedAt = $comment.created_at
            }
            continue
        }
        # A whole line, so that a state that a text only quotes does not count
        $line = [regex]::Match("$($comment.body)", '(?m)^<!-- codex-review-state:v1 (?<json>.*) -->\r?$')
        if (-not $line.Success)
        {
            continue
        }
        $state = ConvertFrom-Json -InputObject $line.Groups['json'].Value
        $review = Get-AnswerValue -InputObject $state -Name 'code_review'
        if ($null -eq $review -or -not $review.PSObject.Properties['commit_sha'])
        {
            $unreadable = $true
            continue
        }
        if ($review.commit_sha -ceq $Commit)
        {
            $found = $review
            $foundAt = $comment.updated_at
        }
    }

    if ($null -eq $found -and -not $unreadable)
    {
        return $null
    }

    return [pscustomobject]@{
        Status = Get-AnswerValue -InputObject $found -Name 'status'
        HasAnyFindings = Get-AnswerValue -InputObject $found -Name 'has_any_findings'
        HasUnresolvedFindings = Get-AnswerValue -InputObject $found -Name 'has_unresolved_findings'
        RequestedAgain = $null -ne $found -and $requestedAt -gt $foundAt
    }
}

function Get-OpenReviewThread
{
    <#
    .SYNOPSIS
    The review threads of a pull request that nobody has marked as resolved, from every page and every reviewer.
    .DESCRIPTION
    A thread stays open after a push that changes its line, because only the mark says that somebody dealt with it.
    Throws when the pages hold fewer threads than GitHub counts.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Place, the address of the first comment, or the path of the file when the thread has none.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [int]$PullRequestNumber,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $subject = "The answer about the review threads of $Repository#$PullRequestNumber"
    $owner, $name = $Repository -split '/', 2
    $arguments = @(
        'api', 'graphql', '--paginate', '--slurp'
        '-f', "owner=$owner", '-f', "name=$name", '-F', "number=$PullRequestNumber"
        '-f', "query=$script:ThreadQuery"
    )
    $output = Invoke-GhOrThrow -Path $Path -ArgumentList $arguments
    $pages = ConvertFrom-Json -InputObject $output -NoEnumerate
    $total = 0
    $threads = @(
        foreach ($page in $pages)
        {
            $found = $page
            foreach ($property in 'data', 'repository', 'pullRequest', 'reviewThreads')
            {
                $found = Get-AnswerValue -InputObject $found -Name $property
            }
            $count = Get-AnswerValue -InputObject $found -Name 'totalCount'
            if ($count -isnot [long])
            {
                throw [System.InvalidOperationException]::new("$subject has no count.")
            }
            $total = [math]::Max($total, $count)
            $found.nodes
        }
    )
    if (@($pages).Count -eq 0 -or $threads.Count -lt $total)
    {
        throw [System.InvalidOperationException]::new("$subject holds $($threads.Count) of $total threads.")
    }

    foreach ($thread in $threads)
    {
        $isResolved = Get-AnswerValue -InputObject $thread -Name 'isResolved'
        if ($isResolved -isnot [bool])
        {
            throw [System.InvalidOperationException]::new("$subject does not say whether a thread is resolved.")
        }
        if (-not $isResolved)
        {
            $comment = @($thread.comments.nodes)[0]
            [pscustomobject]@{ Place = "$($null -ne $comment ? $comment.url : $thread.path)" }
        }
    }
}

Export-ModuleMember -Function @(
    'Get-PullRequestState', 'Get-LatestCheckRun', 'Get-LatestCommitStatus', 'Get-CodexReviewState', 'Get-OpenReviewThread'
)
