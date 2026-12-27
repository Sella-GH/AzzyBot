#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../PullRequestTestHelpers.ps1')
    Import-ScriptModule 'GhCommand', 'PullRequestRead'
    $script:PullRequest = @{ Repository = 'example/project'; PullRequestNumber = 7; Path = $TestDrive }
    $script:Commit = @{ Repository = 'example/project'; Commit = $script:Head; Path = $TestDrive }

    function script:Set-Answer
    {
        [CmdletBinding()]
        param([string]$Output, [int]$ExitCode = 0)

        $script:Answer = [pscustomobject]@{ ExitCode = $ExitCode; Output = $Output; Error = ''; Lines = @('HTTP 502') }
        Mock -ModuleName GhCommand Invoke-Gh { $script:Answer }
    }
}

Describe 'Get-PullRequestState' {
    BeforeEach {
        Reset-FakeGitHub
        Mock -ModuleName GhCommand Invoke-Gh { Get-FakeAnswer $ArgumentList }
    }

    It 'returns the state, the head and the type of the author' {
        $state = Get-PullRequestState @script:PullRequest

        $state.State | Should-BeString 'open' -CaseSensitive
        $state.Merged | Should-BeFalse
        $state.Draft | Should-BeFalse
        $state.Mergeable | Should-BeTrue
        $state.Head | Should-BeString $script:Head -CaseSensitive
        $state.AuthorType | Should-BeString 'User' -CaseSensitive
        Should-Invoke Invoke-Gh -ModuleName GhCommand -Times 1 -Exactly -ParameterFilter {
            ($ArgumentList -join ' ') -ceq 'api repos/example/project/pulls/7'
        }
    }

    It 'keeps a mergeable state that GitHub does not know yet as $null' {
        $script:Fake.PullRequest = @(New-FakePullRequest @{ mergeable = $null })

        (Get-PullRequestState @script:PullRequest).Mergeable | Should-BeNull
    }

    It 'throws for an answer that lacks <Name>' -ForEach @(
        @{ Name = 'mergeable' }
        @{ Name = 'draft' }
        @{ Name = 'head' }
        @{ Name = 'user' }
    ) {
        $answer = New-FakePullRequest
        $answer.Remove($Name)
        $script:Fake.PullRequest = @($answer)

        { Get-PullRequestState @script:PullRequest } | Should-Throw -ExceptionMessage "The answer of gh api * lacks $Name."
    }

    It 'throws for a value of an unknown form: <Case>' -ForEach @(
        @{ Case = 'a state'; Property = @{ state = 'archived' } }
        @{ Case = 'a mergeable state as text'; Property = @{ mergeable = 'true' } }
        @{ Case = 'a short head'; Property = @{ head = @{ sha = 'abc' } } }
    ) {
        $script:Fake.PullRequest = @(New-FakePullRequest $Property)

        { Get-PullRequestState @script:PullRequest } | Should-Throw -ExceptionMessage 'The answer of gh api * has a value of an unknown form.'
    }

    It 'throws for an answer that is no object: <Case>' -ForEach @(
        @{ Case = 'nothing'; Output = '' }
        @{ Case = 'a list'; Output = '[]' }
        @{ Case = 'a text'; Output = 'Not Found' }
    ) {
        Set-Answer $Output

        { Get-PullRequestState @script:PullRequest } | Should-Throw -ExceptionMessage 'gh api * returned no readable answer:*'
    }

    It 'throws for JSON that is cut off' {
        Set-Answer '{"state":"open",'

        { Get-PullRequestState @script:PullRequest } | Should-Throw -ExceptionType ([System.ArgumentException]) -ExceptionMessage '*JSON*'
    }

    It 'throws for a failed request' {
        Set-Answer -Output '' -ExitCode 1

        { Get-PullRequestState @script:PullRequest } | Should-Throw -ExceptionMessage 'gh api * failed (exit code 1): HTTP 502'
    }
}

Describe 'Get-LatestCheckRun' {
    BeforeEach {
        Reset-FakeGitHub
        Mock -ModuleName GhCommand Invoke-Gh { Get-FakeAnswer $ArgumentList }
    }

    It 'asks for every page and takes the runs of each one' {
        $first = @(foreach ($id in 1..100) { New-FakeCheckRun -Id $id -Name "job $id" })
        $script:Fake.CheckRunPages = @(
            @{ total_count = 101; check_runs = $first }
            @{ total_count = 101; check_runs = @(New-FakeCheckRun -Id 101 -Name 'last' -Conclusion 'failure') }
        )

        $runs = @(Get-LatestCheckRun @script:Commit)

        $runs.Count | Should-Be 101
        @($runs | Where-Object Name -EQ 'last').Conclusion | Should-BeString 'failure'
        Should-Invoke Invoke-Gh -ModuleName GhCommand -Times 1 -Exactly -ParameterFilter {
            ($ArgumentList -join ' ') -ceq "api --paginate --slurp repos/example/project/commits/$($script:Head)/check-runs?per_page=100"
        }
    }

    It 'takes the newest run of each name and app, whatever the order' {
        $script:Fake.CheckRunPages = @(
            @{
                total_count = 4
                check_runs = @(
                    (New-FakeCheckRun -Id 9 -Name 'text' -Conclusion 'success')
                    (New-FakeCheckRun -Id 3 -Name 'text' -Conclusion 'failure')
                    (New-FakeCheckRun -Id 2 -Name 'text' -Conclusion 'failure' -App 2)
                    (New-FakeCheckRun -Id 4 -Name 'Text' -Conclusion 'cancelled')
                )
            }
        )

        $runs = @(Get-LatestCheckRun @script:Commit)

        @($runs | ForEach-Object { "$($_.Name) $($_.Conclusion)" } | Sort-Object -CaseSensitive) |
            Should-BeCollection @('Text cancelled', 'text failure', 'text success')
    }

    It 'throws when the pages hold fewer runs than GitHub counts' {
        $script:Fake.CheckRunPages = @(@{ total_count = 2; check_runs = @(New-FakeCheckRun) })

        { Get-LatestCheckRun @script:Commit } | Should-Throw -ExceptionMessage 'gh api * returned 1 of 2 check runs.'
    }

    It 'throws for a page without the count or without the runs: <Case>' -ForEach @(
        @{ Case = 'no count'; Page = @{ check_runs = @() } }
        @{ Case = 'no runs'; Page = @{ total_count = 0 } }
        @{ Case = 'a count that is no number'; Page = @{ total_count = $null; check_runs = @() } }
    ) {
        $script:Fake.CheckRunPages = @($Page)

        { Get-LatestCheckRun @script:Commit } | Should-Throw -ExceptionMessage 'The answer of gh api *'
    }

    It 'throws for a run without a conclusion' {
        $run = New-FakeCheckRun
        $run.Remove('conclusion')
        $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @($run) })

        { Get-LatestCheckRun @script:Commit } | Should-Throw -ExceptionMessage 'The answer of gh api * lacks conclusion.'
    }

    It 'throws for an answer without a page' {
        Set-Answer '[]'

        { Get-LatestCheckRun @script:Commit } | Should-Throw -ExceptionMessage 'gh api * returned no readable answer: `[`]'
    }
}

Describe 'Get-LatestCommitStatus' {
    BeforeEach {
        Reset-FakeGitHub
        Mock -ModuleName GhCommand Invoke-Gh { Get-FakeAnswer $ArgumentList }
    }

    It 'takes the newest status of each context from every page, without regard to capital letters' {
        $script:Fake.StatusPages = @(
            @((New-FakeStatus -Id 5 -Context 'local-check'), (New-FakeStatus -Id 4 -Context 'other' -State 'error')),
            @((New-FakeStatus -Id 2 -Context 'Local-Check' -State 'failure'), (New-FakeStatus -Id 3 -Context 'third'))
        )

        $statuses = @(Get-LatestCommitStatus @script:Commit)

        @($statuses | ForEach-Object { "$($_.Context) $($_.State)" } | Sort-Object) |
            Should-BeCollection @('local-check success', 'other error', 'third success')
    }

    It 'returns nothing for a commit without a status' {
        $script:Fake.StatusPages = @(, @())

        @(Get-LatestCommitStatus @script:Commit) | Should-BeCollection @()
    }

    It 'throws for a status without a state' {
        $script:Fake.StatusPages = @(, @(@{ id = 1; context = 'other' }))

        { Get-LatestCommitStatus @script:Commit } | Should-Throw -ExceptionMessage 'The answer of gh api * lacks state.'
    }
}

Describe 'Get-CodexReviewState' {
    BeforeEach {
        Reset-FakeGitHub
        Mock -ModuleName GhCommand Invoke-Gh { Get-FakeAnswer $ArgumentList }
    }

    It 'returns the state of the commit from any page' {
        $script:Fake.CommentPages = @(
            @(New-FakeComment -Body '@codex review' -Login 'somebody'),
            @(New-FakeComment -HasAnyFindings $true -HasUnresolvedFindings $true)
        )

        $review = Get-CodexReviewState @script:PullRequest -Commit $script:Head

        $review.Status | Should-BeString 'completed' -CaseSensitive
        $review.HasAnyFindings | Should-BeTrue
        $review.HasUnresolvedFindings | Should-BeTrue
        Should-Invoke Invoke-Gh -ModuleName GhCommand -Times 1 -Exactly -ParameterFilter {
            ($ArgumentList -join ' ') -ceq 'api --paginate --slurp repos/example/project/issues/7/comments?per_page=100'
        }
    }

    It 'reads the line of a comment with CRLF line endings' {
        $comment = New-FakeComment
        $comment.body = $comment.body.Replace("`n", "`r`n")
        $script:Fake.CommentPages = @(, @($comment))

        (Get-CodexReviewState @script:PullRequest -Commit $script:Head).Status | Should-BeString 'completed'
    }

    It 'returns nothing for <Case>' -ForEach @(
        @{ Case = 'no comment'; Option = $null }
        @{ Case = 'the state of an older commit'; Option = @{ Commit = 'b' * 40 } }
        @{ Case = 'a line that another account wrote'; Option = @{ Login = 'somebody' } }
        @{ Case = 'a login that only looks alike'; Option = @{ Login = 'chatgpt-codex-connector' } }
        @{ Case = 'a state that a text quotes'; Option = @{ Body = 'You wrote <!-- codex-review-state:v1 {"code_review":null} -->' } }
    ) {
        $comments = @(if ($null -ne $Option) { New-FakeComment @Option })
        $script:Fake.CommentPages = @(, $comments)

        Get-CodexReviewState @script:PullRequest -Commit $script:Head | Should-BeNull
    }

    It 'leaves out a comment of a deleted account' {
        $comment = New-FakeComment
        $comment.user = $null
        $script:Fake.CommentPages = @(, @($comment))

        Get-CodexReviewState @script:PullRequest -Commit $script:Head | Should-BeNull
    }

    It 'returns a state without any field when it does not say its commit: <Case>' -ForEach @(
        @{ Case = 'no code_review'; Json = '{"security_review":{}}' }
        @{ Case = 'no commit_sha'; Json = '{"code_review":{"status":"completed","has_unresolved_findings":false}}' }
    ) {
        $script:Fake.CommentPages = @(, @(New-FakeComment -Body "<!-- codex-review-state:v1 $Json -->"))

        $review = Get-CodexReviewState @script:PullRequest -Commit $script:Head

        $review.Status | Should-BeNull
        $review.HasUnresolvedFindings | Should-BeNull
    }

    It 'says whether the review was asked for again after its state: <Case>' -ForEach @(
        @{ Case = 'a newer request'; Request = @{ CreatedAt = '2001-03-31T12:00:01Z' }; Expected = $true }
        @{ Case = 'the newest of several requests'; Request = @{ Body = "@codex review`nPlease."; CreatedAt = '2001-03-31T12:00:01Z' }; Expected = $true }
        @{ Case = 'a request before the last change of the state'; Request = @{ CreatedAt = '2001-03-31T11:59:59Z' }; Expected = $false }
        @{ Case = 'a comment that only names the command'; Request = @{ Body = 'Write @codex review again.'; CreatedAt = '2001-03-31T12:00:01Z' }; Expected = $false }
        @{ Case = 'a newer comment of the reviewer itself'; Request = @{ Login = 'chatgpt-codex-connector[bot]'; CreatedAt = '2001-03-31T12:00:01Z' }; Expected = $false }
    ) {
        $option = @{ Login = 'somebody'; Body = '@codex review' }
        foreach ($key in $Request.Keys)
        {
            $option[$key] = $Request[$key]
        }
        $script:Fake.CommentPages = @(, @(
                (New-FakeComment -Status 'failed' -CreatedAt '2001-03-31T11:00:00Z' -UpdatedAt '2001-03-31T12:00:00Z')
                (New-FakeComment -Body '@codex review' -Login 'somebody' -CreatedAt '2001-03-31T11:30:00Z')
                (New-FakeComment @option)
            ))

        (Get-CodexReviewState @script:PullRequest -Commit $script:Head).RequestedAgain | Should-Be $Expected
    }

    It 'throws for a state that is no JSON' {
        $script:Fake.CommentPages = @(, @(New-FakeComment -Body '<!-- codex-review-state:v1 {"code_review": -->'))

        { Get-CodexReviewState @script:PullRequest -Commit $script:Head } |
            Should-Throw -ExceptionType ([System.ArgumentException]) -ExceptionMessage '*JSON*'
    }
}
