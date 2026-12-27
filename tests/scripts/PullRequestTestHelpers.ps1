# The stand-in for what gh answers about a pull request. Dot-source it in the BeforeAll of a test file, after TestHelpers.ps1:
#   . (Join-Path $PSScriptRoot '../PullRequestTestHelpers.ps1')
# Reset-FakeGitHub sets the answers of a pull request that is ready, a test changes $script:Fake,
# and a mock of Invoke-Gh returns Get-FakeAnswer $ArgumentList.
# Pester runs only *.Tests.ps1, so this file is not a test.

$script:Head = 'a' * 40

function script:New-FakePullRequest
{
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([hashtable]$Property = @{})

    $answer = @{
        state = 'open'
        merged = $false
        draft = $false
        mergeable = $true
        head = @{ sha = $script:Head }
        user = @{ login = 'somebody'; type = 'User' }
    }
    foreach ($key in $Property.Keys)
    {
        $answer[$key] = $Property[$key]
    }

    return $answer
}

function script:New-FakeCheckRun
{
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [int]$Id = 1,
        [string]$Name = 'build',
        [string]$Status = 'completed',
        [string]$Conclusion = 'success',
        [int]$App = 1
    )

    return @{ id = $Id; name = $Name; status = $Status; conclusion = $Conclusion; app = @{ id = $App } }
}

function script:New-FakeStatus
{
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([int]$Id = 1, [string]$Context = 'local-check', [string]$State = 'success')

    return @{ id = $Id; context = $Context; state = $State }
}

# The summary comment of Codex with its hidden line, as GitHub returns it
function script:New-FakeComment
{
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [string]$Commit = $script:Head,
        [string]$Status = 'completed',
        [bool]$HasAnyFindings = $false,
        [bool]$HasUnresolvedFindings = $false,
        [string]$Login = 'chatgpt-codex-connector[bot]',
        [string]$Body = '',
        [string]$CreatedAt = '2001-03-31T11:00:00Z',
        [string]$UpdatedAt = $CreatedAt
    )

    if (-not $Body)
    {
        $state = @{
            code_review = @{
                commit_sha = $Commit
                status = $Status
                has_any_findings = $HasAnyFindings
                has_unresolved_findings = $HasUnresolvedFindings
            }
        }
        $json = ConvertTo-Json -InputObject $state -Depth 3 -Compress
        $Body = "<!-- codex-pull-request-review-summary -->`n<!-- codex-review-state:v1 $json -->`n`nSummary"
    }

    return @{ user = @{ login = $Login }; body = $Body; created_at = $CreatedAt; updated_at = $UpdatedAt }
}

function script:Reset-FakeGitHub
{
    [CmdletBinding()]
    param()

    $script:Fake = @{
        # One answer for each read, and the last one for every read after it
        PullRequest = @(New-FakePullRequest)
        PullRequestReads = 0
        CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun) })
        StatusPages = @(, @(New-FakeStatus))
        CommentPages = @(, @(New-FakeComment))
    }
}

# The answer of gh api --paginate --slurp: one array with one element for each page
function script:ConvertTo-SlurpedJson
{
    [CmdletBinding()]
    [OutputType([string])]
    param([object[]]$Page)

    $json = @(foreach ($entry in $Page) { ConvertTo-Json -InputObject $entry -Depth 6 -Compress }) -join ','

    return "[$json]"
}

function script:Get-FakeAnswer
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string[]]$ArgumentList)

    $uri = $ArgumentList[-1]
    $output = switch -Regex ($uri)
    {
        '/check-runs\?' { ConvertTo-SlurpedJson $script:Fake.CheckRunPages; break }
        '/statuses\?' { ConvertTo-SlurpedJson $script:Fake.StatusPages; break }
        '/comments\?' { ConvertTo-SlurpedJson $script:Fake.CommentPages; break }
        '/pulls/[0-9]+\z'
        {
            $index = [math]::Min($script:Fake.PullRequestReads, $script:Fake.PullRequest.Count - 1)
            $script:Fake.PullRequestReads++
            ConvertTo-Json -InputObject $script:Fake.PullRequest[$index] -Depth 4 -Compress
            break
        }
        default { throw "No answer is prepared for gh $($ArgumentList -join ' ')" }
    }

    return [pscustomobject]@{ ExitCode = 0; Output = $output; Error = ''; Lines = @() }
}
