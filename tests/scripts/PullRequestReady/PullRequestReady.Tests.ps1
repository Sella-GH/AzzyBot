#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../PullRequestTestHelpers.ps1')
    Import-ScriptModule 'GhCommand', 'PullRequestReady'
    $script:PullRequest = @{ Repository = 'example/project'; PullRequestNumber = 7; Path = $TestDrive }

    function script:Get-Reason
    {
        [CmdletBinding()]
        [OutputType([object[]])]
        param([hashtable]$Option = @{})

        return @((Get-PullRequestReadiness @script:PullRequest @Option).Reason)
    }
}

Describe 'Get-PullRequestReadiness' {
    BeforeEach {
        Reset-FakeGitHub
        Mock -ModuleName GhCommand Invoke-Gh { Get-FakeAnswer $ArgumentList }
    }

    It 'gives no reason for a pull request that is ready, with its head' {
        $result = Get-PullRequestReadiness @script:PullRequest

        $result.Head | Should-BeString $script:Head -CaseSensitive
        @($result.Reason) | Should-BeCollection @()
    }

    It 'names one reason for <Case>' -ForEach @(
        @{
            Case = 'a merged pull request'
            Pull = @{ state = 'closed'; merged = $true; mergeable = $null }
            Text = 'the pull request is not open, it is merged'
            Pending = $false
        }
        @{
            Case = 'a closed pull request'
            Pull = @{ state = 'closed'; mergeable = $false }
            Text = 'the pull request is not open, it is closed'
            Pending = $false
        }
        @{ Case = 'a draft'; Pull = @{ draft = $true }; Text = 'the pull request is a draft'; Pending = $false }
        @{ Case = 'a merge conflict'; Pull = @{ mergeable = $false }; Text = 'the pull request has a merge conflict'; Pending = $false }
        @{
            Case = 'a merge state that is not known yet'
            Pull = @{ mergeable = $null }
            Text = 'GitHub does not know yet whether the pull request has a merge conflict'
            Pending = $true
        }
    ) {
        $script:Fake.PullRequest = @(New-FakePullRequest $Pull)

        $reasons = Get-Reason

        $reasons.Text | Should-BeString $Text -CaseSensitive
        $reasons.Pending | Should-Be $Pending
    }

    It 'names one reason for a check run that is <Case>' -ForEach @(
        @{ Case = 'running'; Status = 'in_progress'; Conclusion = ''; Pending = $true; Text = '*has not completed, its status is in_progress' }
        @{ Case = 'queued'; Status = 'queued'; Conclusion = ''; Pending = $true; Text = '*has not completed, its status is queued' }
        @{ Case = 'failed'; Status = 'completed'; Conclusion = 'failure'; Pending = $false; Text = "the check run 'build' ended with failure" }
        @{ Case = 'cancelled'; Status = 'completed'; Conclusion = 'cancelled'; Pending = $false; Text = '*ended with cancelled' }
        @{ Case = 'timed out'; Status = 'completed'; Conclusion = 'timed_out'; Pending = $false; Text = '*ended with timed_out' }
        @{ Case = 'without a conclusion'; Status = 'completed'; Conclusion = ''; Pending = $false; Text = '*ended with ' }
    ) {
        $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun -Status $Status -Conclusion $Conclusion) })

        $reasons = Get-Reason

        $reasons.Text | Should-BeLikeString $Text
        $reasons.Pending | Should-Be $Pending
    }

    It 'passes a check run that ended with <Conclusion>' -ForEach @(
        @{ Conclusion = 'neutral' }
        @{ Conclusion = 'skipped' }
    ) {
        $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun -Conclusion $Conclusion) })

        Get-Reason | Should-BeCollection @()
    }

    It 'takes a head without a check run as not ready yet' {
        $script:Fake.CheckRunPages = @(@{ total_count = 0; check_runs = @() })

        $reasons = Get-Reason

        $reasons.Text | Should-BeLikeString 'the head has no check run.*'
        $reasons.Pending | Should-BeTrue
    }

    It 'asks for no check run with -WithoutCheckRuns' {
        $script:Fake.CheckRunPages = @(@{ total_count = 0; check_runs = @() })

        Get-Reason @{ WithoutCheckRuns = $true } | Should-BeCollection @()
    }

    It 'still judges a check run that is there with -WithoutCheckRuns' {
        $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun -Conclusion 'failure') })

        (Get-Reason @{ WithoutCheckRuns = $true }).Text | Should-BeLikeString "the check run '*' ended with failure"
    }

    It 'judges only the newest run of a name' {
        $script:Fake.CheckRunPages = @(
            @{ total_count = 2; check_runs = @((New-FakeCheckRun -Id 1 -Conclusion 'failure'), (New-FakeCheckRun -Id 2)) }
        )

        Get-Reason | Should-BeCollection @()
    }

    It 'finds a failed run on the second page' {
        $script:Fake.CheckRunPages = @(
            @{ total_count = 2; check_runs = @(New-FakeCheckRun -Id 1) }
            @{ total_count = 2; check_runs = @(New-FakeCheckRun -Id 2 -Name 'late' -Conclusion 'failure') }
        )

        (Get-Reason).Text | Should-BeString "the check run 'late' ended with failure"
    }

    It 'names a commit status that is <State>' -ForEach @(
        @{ State = 'failure'; Pending = $false }
        @{ State = 'error'; Pending = $false }
        @{ State = 'pending'; Pending = $true }
    ) {
        $script:Fake.StatusPages = @(, @((New-FakeStatus -Id 1), (New-FakeStatus -Id 2 -Context 'deploy' -State $State)))

        $reasons = Get-Reason

        $reasons.Text | Should-BeString "the commit status 'deploy' is $State"
        $reasons.Pending | Should-Be $Pending
    }

    It 'judges only the newest status of a context' {
        $script:Fake.StatusPages = @(, @((New-FakeStatus -Id 2), (New-FakeStatus -Id 1 -State 'failure')))

        Get-Reason | Should-BeCollection @()
    }

    It 'says how to post a missing status local-check, and never waits for it' {
        $script:Fake.StatusPages = @(, @())

        $reasons = Get-Reason

        $reasons.Text | Should-BeString "the commit status 'local-check' is missing. Post it with: pwsh scripts/Invoke-LocalCheck.ps1 -PostStatus"
        $reasons.Pending | Should-BeFalse
    }

    It 'names a failed status local-check once, with how to post it' {
        $script:Fake.StatusPages = @(, @(New-FakeStatus -State 'failure'))

        $reasons = Get-Reason

        $reasons.Text | Should-BeString "the commit status 'local-check' is failure. Post it with: pwsh scripts/Invoke-LocalCheck.ps1 -PostStatus"
        $reasons.Pending | Should-BeFalse
    }

    It 'asks for no status local-check with -WithoutLocalCheck' {
        $script:Fake.StatusPages = @(, @())

        Get-Reason @{ WithoutLocalCheck = $true } | Should-BeCollection @()
    }

    It 'still judges a status local-check that is there with -WithoutLocalCheck' {
        $script:Fake.StatusPages = @(, @(New-FakeStatus -State 'failure'))

        (Get-Reason @{ WithoutLocalCheck = $true }).Text | Should-BeString "the commit status 'local-check' is failure"
    }

    It 'names the review of Codex that <Case>' -ForEach @(
        @{ Case = 'has not started'; Option = $null; Pending = $true; Text = 'the Codex review of the head has not started, comment ?@codex review? after a push' }
        @{ Case = 'is of an older commit'; Option = @{ Commit = 'b' * 40 }; Pending = $true; Text = '*has not started*' }
        @{ Case = 'another account claims'; Option = @{ Login = 'somebody' }; Pending = $true; Text = '*has not started*' }
        @{ Case = 'is running'; Option = @{ Status = 'running' }; Pending = $true; Text = 'the Codex review of the head is running' }
        @{ Case = 'failed'; Option = @{ Status = 'failed'; HasAnyFindings = $true }; Pending = $false; Text = 'the Codex review of the head failed, comment ?@codex review? to ask for it again' }
        @{ Case = 'has an unknown status'; Option = @{ Status = 'stopped' }; Pending = $false; Text = "*unknown or missing status: 'stopped'" }
        @{
            Case = 'has open findings'
            Option = @{ HasAnyFindings = $true; HasUnresolvedFindings = $true }
            Pending = $false
            Text = 'the Codex review of the head has open findings. Whether answered findings are enough is a decision of a person'
        }
    ) {
        $comments = @(if ($null -ne $Option) { New-FakeComment @Option })
        $script:Fake.CommentPages = @(, $comments)

        $reasons = Get-Reason

        $reasons.Text | Should-BeLikeString $Text
        $reasons.Pending | Should-Be $Pending
    }

    It 'waits for the new review when a failed one is asked for again' {
        $script:Fake.CommentPages = @(, @(
                (New-FakeComment -Status 'failed' -HasAnyFindings $true)
                (New-FakeComment -Body '@codex review' -Login 'somebody' -CreatedAt '2001-03-31T12:00:00Z')
            ))

        $reasons = Get-Reason

        $reasons.Text | Should-BeString 'the Codex review of the head failed, and the new one has not started'
        $reasons.Pending | Should-BeTrue
    }

    It 'does not take a completed review whose state is incomplete: <Case>' -ForEach @(
        @{ Case = 'no has_unresolved_findings'; Field = '"has_any_findings":false' }
        @{ Case = 'no has_any_findings'; Field = '"has_unresolved_findings":false' }
        @{ Case = 'null'; Field = '"has_any_findings":false,"has_unresolved_findings":null' }
        @{ Case = 'a text'; Field = '"has_any_findings":false,"has_unresolved_findings":"false"' }
    ) {
        $json = "{`"code_review`":{`"commit_sha`":`"$($script:Head)`",`"status`":`"completed`",$Field}}"
        $script:Fake.CommentPages = @(, @(New-FakeComment -Body "<!-- codex-review-state:v1 $json -->"))

        (Get-Reason).Text | Should-BeString 'the state of the Codex review does not say whether findings are open'
    }

    It 'passes a review whose findings are all resolved' {
        $script:Fake.CommentPages = @(, @(New-FakeComment -HasAnyFindings $true))

        Get-Reason | Should-BeCollection @()
    }

    It 'asks for no Codex review with -WithoutCodex and reads no comment' {
        $script:Fake.CommentPages = @(, @())

        Get-Reason @{ WithoutCodex = $true } | Should-BeCollection @()
        Should-Invoke Invoke-Gh -ModuleName GhCommand -Times 0 -Exactly -ParameterFilter { $ArgumentList[-1] -like '*/comments*' }
    }

    It 'asks for no Codex review of a pull request of a bot' {
        $script:Fake.PullRequest = @(New-FakePullRequest @{ user = @{ login = 'update[bot]'; type = 'Bot' } })
        $script:Fake.CommentPages = @(, @())

        Get-Reason | Should-BeCollection @()
        Should-Invoke Invoke-Gh -ModuleName GhCommand -Times 0 -Exactly -ParameterFilter { $ArgumentList[-1] -like '*/comments*' }
    }

    It 'gives every reason at once' {
        $script:Fake.PullRequest = @(New-FakePullRequest @{ draft = $true })
        $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun -Conclusion 'failure') })
        $script:Fake.StatusPages = @(, @())
        $script:Fake.CommentPages = @(, @())

        @(Get-Reason).Count | Should-Be 4
    }

    It 'reports only that the head moved, and names the head that it judged' {
        $script:Fake.PullRequest = @(
            (New-FakePullRequest)
            (New-FakePullRequest @{ head = @{ sha = 'b' * 40 } })
        )

        $result = Get-PullRequestReadiness @script:PullRequest

        $result.Head | Should-BeString $script:Head
        @($result.Reason).Text | Should-BeString "the head moved to $('b' * 40) during the reading"
        @($result.Reason).Pending | Should-BeTrue
    }

    It 'judges the state that it reads at the end' {
        $script:Fake.PullRequest = @(
            (New-FakePullRequest)
            (New-FakePullRequest @{ state = 'closed' })
        )

        (Get-Reason).Text | Should-BeString 'the pull request is not open, it is closed'
    }
}

Describe 'Wait-PullRequestReadiness' {
    BeforeEach {
        Reset-FakeGitHub
        $script:Now = [System.DateTimeOffset]'2001-03-31T12:00:00Z'
        $script:Pauses = 0
        # What the answers become after a pause
        $script:Then = { }
        Mock -ModuleName GhCommand Invoke-Gh { Get-FakeAnswer $ArgumentList }
        Mock -ModuleName PullRequestReady Get-UtcNow { $script:Now }
        Mock -ModuleName PullRequestReady Start-Sleep {
            $script:Now = $script:Now.AddSeconds($Seconds)
            $script:Pauses++
            & $script:Then
        }
        Mock -ModuleName PullRequestReady Write-Host { }
    }

    It 'returns at once when no reason is left' {
        @((Wait-PullRequestReadiness @script:PullRequest).Reason) | Should-BeCollection @()

        $script:Pauses | Should-Be 0
    }

    It 'reads again every 30 seconds until the pending reasons are gone' {
        $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun -Status 'in_progress') })
        $script:Then = {
            if ($script:Pauses -eq 3)
            {
                $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun) })
            }
        }

        @((Wait-PullRequestReadiness @script:PullRequest).Reason) | Should-BeCollection @()

        $script:Pauses | Should-Be 3
        Should-Invoke Start-Sleep -ModuleName PullRequestReady -Times 3 -Exactly -ParameterFilter { $Seconds -eq 30 }
        Should-Invoke Write-Host -ModuleName PullRequestReady -Times 1 -Exactly
    }

    It 'ends at once on a final reason, also beside a pending one' {
        $script:Fake.PullRequest = @(New-FakePullRequest @{ mergeable = $false })
        $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun -Status 'queued') })

        @((Wait-PullRequestReadiness @script:PullRequest).Reason).Count | Should-Be 2

        $script:Pauses | Should-Be 0
    }

    It 'gives up after the time limit with the open reasons' {
        $script:Fake.CommentPages = @(, @())

        $result = Wait-PullRequestReadiness @script:PullRequest -TimeoutMinutes 2

        @($result.Reason).Text | Should-BeLikeString '*has not started*'
        $script:Pauses | Should-Be 4
    }

    It 'repeats a single failed read and goes on' {
        $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun -Status 'queued') })
        $script:Failing = @(2)
        $script:Read = 0
        Mock -ModuleName GhCommand Invoke-Gh {
            if ($ArgumentList[-1] -like '*/check-runs*')
            {
                $script:Read++
                if ($script:Read -in $script:Failing)
                {
                    return [pscustomobject]@{ ExitCode = 1; Output = ''; Error = ''; Lines = @('HTTP 502') }
                }
            }

            return Get-FakeAnswer $ArgumentList
        }
        $script:Then = {
            if ($script:Pauses -eq 2)
            {
                $script:Fake.CheckRunPages = @(@{ total_count = 1; check_runs = @(New-FakeCheckRun) })
            }
        }

        @((Wait-PullRequestReadiness @script:PullRequest).Reason) | Should-BeCollection @()

        $script:Pauses | Should-Be 2
    }

    It 'throws after three failed reads in a row' {
        Mock -ModuleName GhCommand Invoke-Gh { [pscustomobject]@{ ExitCode = 1; Output = ''; Error = ''; Lines = @('HTTP 502') } }

        { Wait-PullRequestReadiness @script:PullRequest } | Should-Throw -ExceptionMessage 'gh api * failed (exit code 1): HTTP 502'

        $script:Pauses | Should-Be 2
    }

    It 'throws at the time limit when no read succeeded' {
        Mock -ModuleName GhCommand Invoke-Gh { [pscustomobject]@{ ExitCode = 0; Output = '{'; Error = ''; Lines = @() } }
        Mock -ModuleName PullRequestReady Start-Sleep { $script:Now = $script:Now.AddHours(1) }

        { Wait-PullRequestReadiness @script:PullRequest } | Should-Throw -ExceptionType ([System.ArgumentException]) -ExceptionMessage '*JSON*'
    }
}
