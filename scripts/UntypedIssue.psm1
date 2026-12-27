# The issues of a repository that have no issue type, read with gh from the GitHub API.
# The rule is in docs/000-handbook/020-issues-and-labels.md, and scripts/Find-UntypedIssue.ps1 is the command line.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GhCommand.psm1')

function Read-IssueList
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Path, [string]$Uri)

    $output = Invoke-GhOrThrow -Path $Path -ArgumentList @('api', '--paginate', '--slurp', $Uri)
    # --slurp gives one array with one array for each page, so anything else is no list of issues
    if ($output -cnotmatch '^\[')
    {
        throw "gh api $Uri returned no list: $output"
    }

    foreach ($page in (ConvertFrom-Json -InputObject $output -NoEnumerate))
    {
        foreach ($issue in $page)
        {
            $issue
        }
    }
}

function Get-UntypedIssue
{
    <#
    .SYNOPSIS
    The open issues and the issues closed within ClosedDays days that have no issue type.
    .DESCRIPTION
    Repository is owner/name, and without it the repository of the checkout in Path, as gh reads it.
    ClosedDays 0 leaves closed issues out.
    Pull requests are left out.
    Throws when a request fails, so that a failure is never an empty list.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Repository and Issue, a list by number of objects with Number, Title, State and Url.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Repository = '',

        [ValidateRange(0, 36500)]
        [int]$ClosedDays = 30,

        [Parameter(Mandatory)]
        [string]$Path,

        [System.DateTimeOffset]$Now = [System.TimeProvider]::System.GetUtcNow()
    )

    $Repository = Get-GhRepository -Path $Path -Repository $Repository

    $cutoff = $Now.AddDays(-$ClosedDays)
    $issues = @(
        Read-IssueList -Path $Path -Uri "repos/$Repository/issues?state=open&per_page=100"
        if ($ClosedDays -gt 0)
        {
            # since names the time of the last change, which is never before the time of closing
            $since = $cutoff.UtcDateTime.ToString(
                'yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
            Read-IssueList -Path $Path -Uri "repos/$Repository/issues?state=closed&since=$since&per_page=100"
        }
    )

    # An issue that is closed between the two requests is in both lists, so the number is the key
    $untyped = [System.Collections.Generic.SortedDictionary[int, pscustomobject]]::new()
    foreach ($issue in $issues)
    {
        $type = $issue.PSObject.Properties['type']
        if ($issue.PSObject.Properties['pull_request'] -or ($type -and $null -ne $type.Value))
        {
            continue
        }
        if ($issue.state -ne 'open' -and
            ($null -eq $issue.closed_at -or [System.DateTimeOffset]$issue.closed_at -lt $cutoff))
        {
            continue
        }
        $untyped[[int]$issue.number] = [pscustomobject]@{
            Number = [int]$issue.number
            Title = $issue.title
            State = $issue.state
            Url = $issue.html_url
        }
    }

    return [pscustomobject]@{ Repository = $Repository; Issue = @($untyped.Values) }
}

Export-ModuleMember -Function Get-UntypedIssue
