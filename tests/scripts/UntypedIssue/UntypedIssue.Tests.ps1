#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'UntypedIssue'
    $script:Now = [System.DateTimeOffset]'2001-03-31T12:00:00Z'

    function script:New-Issue
    {
        [CmdletBinding()]
        [OutputType([hashtable])]
        param([int]$Number, [hashtable]$Property = @{})

        $issue = @{
            number = $Number
            title = "Issue $Number"
            state = 'open'
            html_url = "https://example.test/$Number"
            closed_at = $null
            type = $null
        }
        foreach ($key in $Property.Keys)
        {
            $issue[$key] = $Property[$key]
        }

        return $issue
    }

    # The answer of gh api --paginate --slurp: one array with one array for each page
    function script:ConvertTo-Answer
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([object[]]$Page)

        $json = @($Page | ForEach-Object { ConvertTo-Json -InputObject @($_) -Depth 4 -Compress }) -join ','

        return [pscustomobject]@{ ExitCode = 0; Output = "[$json]"; Error = ''; Lines = @() }
    }

    function script:Get-Found
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([hashtable]$Option = @{})

        return Get-UntypedIssue -Repository 'example/project' -Path $TestDrive -Now $script:Now @Option
    }
}

Describe 'Get-UntypedIssue' {
    BeforeEach {
        $script:Open = @(, @())
        $script:Closed = @(, @())
        Mock -ModuleName GhCommand Invoke-Gh {
            $page = if ($ArgumentList[-1] -like '*state=open*') { $script:Open } else { $script:Closed }

            return ConvertTo-Answer $page
        }
    }

    It 'lists the issues without a type of every page, by number' {
        $script:Open = @(@((New-Issue 7), (New-Issue 3 @{ type = @{ name = 'Bug' } })), @((New-Issue 2)))

        $result = Get-Found

        $result.Repository | Should-BeString 'example/project'
        $result.Issue.Number | Should-BeCollection @(2, 7)
        $result.Issue[1].Title | Should-BeString 'Issue 7' -CaseSensitive
        $result.Issue[1].State | Should-BeString 'open' -CaseSensitive
        $result.Issue[1].Url | Should-BeString 'https://example.test/7' -CaseSensitive
    }

    It 'leaves pull requests out and takes an issue without the property type as one without a type' {
        $pullRequest = New-Issue 1 @{ pull_request = @{ url = 'x' } }
        $bare = New-Issue 2
        $bare.Remove('type')
        $script:Open = @(, @($pullRequest, $bare))

        (Get-Found).Issue.Number | Should-BeCollection @(2)
    }

    It 'takes a closed issue only when it was closed within the days' {
        $script:Closed = @(, @(
                (New-Issue 1 @{ state = 'closed'; closed_at = '2001-03-01T12:00:00Z' })
                (New-Issue 2 @{ state = 'closed'; closed_at = '2001-03-01T11:59:59Z' })
                (New-Issue 3 @{ state = 'closed'; closed_at = '2001-03-30T00:00:00Z'; type = @{ name = 'Task' } })
            ))

        (Get-Found).Issue.Number | Should-BeCollection @(1)
    }

    It 'lists an issue once that both requests return' {
        $script:Open = @(, @(New-Issue 5))
        $script:Closed = @(, @(New-Issue 5 @{ state = 'closed'; closed_at = '2001-03-31T11:00:00Z' }))

        (Get-Found).Issue.Number | Should-BeCollection @(5)
    }

    It 'asks for every page of the open and of the closed issues since the time that the days give' {
        $null = Get-Found @{ ClosedDays = 10 }

        Should-Invoke Invoke-Gh -ModuleName GhCommand -Times 1 -Exactly -ParameterFilter {
            ($ArgumentList -join ' ') -ceq 'api --paginate --slurp repos/example/project/issues?state=open&per_page=100'
        }
        Should-Invoke Invoke-Gh -ModuleName GhCommand -Times 1 -Exactly -ParameterFilter {
            ($ArgumentList -join ' ') -ceq 'api --paginate --slurp repos/example/project/issues?state=closed&since=2001-03-21T12:00:00Z&per_page=100'
        }
    }

    It 'leaves closed issues out with 0 days' {
        $script:Closed = @(, @(New-Issue 1 @{ state = 'closed'; closed_at = '2001-03-31T11:00:00Z' }))

        (Get-Found @{ ClosedDays = 0 }).Issue | Should-BeCollection @()
        Should-Invoke Invoke-Gh -ModuleName GhCommand -Times 1 -Exactly
    }

    It 'takes the repository of the checkout from gh without one' {
        Mock -ModuleName GhCommand Invoke-Gh {
            [pscustomobject]@{ ExitCode = 0; Output = 'example/checkout'; Error = ''; Lines = @() }
        } -ParameterFilter { $ArgumentList[0] -eq 'repo' }

        (Get-UntypedIssue -Path $TestDrive -Now $script:Now).Repository | Should-BeString 'example/checkout'
        Should-Invoke Invoke-Gh -ModuleName GhCommand -Times 2 -Exactly -ParameterFilter { $ArgumentList[-1] -like 'repos/example/checkout/issues*' }
    }

    It 'throws for a failed request and never gives an empty list' {
        Mock -ModuleName GhCommand Invoke-Gh {
            [pscustomobject]@{ ExitCode = 1; Output = ''; Error = 'HTTP 502'; Lines = @('HTTP 502') }
        } -ParameterFilter { $ArgumentList[-1] -like '*state=closed*' }

        { Get-Found } | Should-Throw -ExceptionMessage 'gh api *state=closed* failed (exit code 1): HTTP 502'
    }

    It 'throws for an answer that is no list: <Case>' -ForEach @(
        @{ Case = 'nothing'; Output = '' }
        @{ Case = 'an object'; Output = '{"message":"Not Found"}' }
        @{ Case = 'a list behind a character without width'; Output = "$([char]0x200B)[[]]" }
    ) {
        $script:Answer = $Output
        Mock -ModuleName GhCommand Invoke-Gh {
            [pscustomobject]@{ ExitCode = 0; Output = $script:Answer; Error = ''; Lines = @() }
        }

        { Get-Found } | Should-Throw -ExceptionMessage 'gh api * returned no list:*'
    }

    It 'refuses a repository that is not owner and name' {
        { Get-UntypedIssue -Repository 'project' -Path $TestDrive } | Should-Throw -ExceptionMessage "The repository 'project' is not of the form owner/name."
    }
}
