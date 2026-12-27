#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'GhCommand', 'PullRequestReady'
    $script:Command = Join-Path $script:Scripts 'Test-PullRequestReady.ps1'
}

Describe 'Test-PullRequestReady.ps1' {
    BeforeEach {
        Mock Find-Gh { 'gh' }
        Mock Get-PullRequestReadiness { [pscustomobject]@{ Head = 'abc123'; Reason = @() } }
        Mock Wait-PullRequestReadiness { [pscustomobject]@{ Head = 'abc123'; Reason = @() } }
    }

    It 'exits with 0 and names the head of a pull request that is ready' {
        $output = @(& $script:Command -PullRequest 7 -Repository 'example/project')

        $LASTEXITCODE | Should-Be 0
        $output | Should-BeString 'pull-request-ready: READY, example/project#7 at head abc123' -CaseSensitive
        Should-Invoke Get-PullRequestReadiness -Times 1 -Exactly -ParameterFilter {
            $Repository -eq 'example/project' -and $PullRequestNumber -eq 7 -and -not $WithoutCheckRuns -and
            -not $WithoutCodex -and -not $WithoutLocalCheck
        }
        Should-Invoke Wait-PullRequestReadiness -Times 0 -Exactly
    }

    It 'prints each reason on a line and exits with 1' {
        Mock Get-PullRequestReadiness {
            [pscustomobject]@{
                Head = 'abc123'
                Reason = @([pscustomobject]@{ Text = 'one' }, [pscustomobject]@{ Text = 'two' })
            }
        }

        $output = @(& $script:Command -PullRequest 7 -Repository 'example/project')

        $LASTEXITCODE | Should-Be 1
        $output | Should-BeCollection @(
            'pull-request-ready: one', 'pull-request-ready: two',
            'pull-request-ready: NOT READY, example/project#7 at head abc123')
    }

    It 'waits with -Wait and hands on the time limit and the switches' {
        $null = & $script:Command -PullRequest 7 -Repository 'example/project' -Wait -TimeoutMinutes 3 -WithoutCheckRuns -WithoutCodex -WithoutLocalCheck

        $LASTEXITCODE | Should-Be 0
        Should-Invoke Wait-PullRequestReadiness -Times 1 -Exactly -ParameterFilter {
            $TimeoutMinutes -eq 3 -and $WithoutCheckRuns -and $WithoutCodex -and $WithoutLocalCheck
        }
    }

    It 'exits with 2 when the check fails, and not with the 1 of not ready' {
        Mock Get-PullRequestReadiness { throw [System.InvalidOperationException]::new('gh api failed') }

        $output = @(& $script:Command -PullRequest 7 -Repository 'example/project')

        $LASTEXITCODE | Should-Be 2
        $output | Should-BeCollection @()
    }

    It 'exits with 2 without gh' {
        Mock Find-Gh { $null }

        $null = & $script:Command -PullRequest 7 -Repository 'example/project'

        $LASTEXITCODE | Should-Be 2
        Should-Invoke Get-PullRequestReadiness -Times 0 -Exactly
    }

    It 'exits with 2 without a number, and asks for none' {
        $run = Invoke-ChildScript $script:Command @()

        $run.ExitCode | Should-Be 2
        ($run.Line -join ' ') | Should-BeString 'pull-request-ready: the check failed: Name the pull request with -PullRequest <number>.'
    }
}
