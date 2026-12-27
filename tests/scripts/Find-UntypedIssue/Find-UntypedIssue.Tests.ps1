#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'UntypedIssue'
    $script:Command = Join-Path $script:Scripts 'Find-UntypedIssue.ps1'
}

Describe 'Find-UntypedIssue.ps1' {
    It 'exits with 0 and says so when every issue has a type' {
        Mock Get-UntypedIssue { [pscustomobject]@{ Repository = 'example/project'; Issue = @() } }

        $output = @(& $script:Command -Repository 'example/project' -ClosedDays 7)

        $LASTEXITCODE | Should-Be 0
        $output | Should-BeString 'untyped-issue: OK, every open issue and every issue closed in the last 7 days of example/project has a type.'
        Should-Invoke Get-UntypedIssue -Times 1 -Exactly -ParameterFilter {
            $Repository -eq 'example/project' -and $ClosedDays -eq 7
        }
    }

    It 'names no closed issues with 0 days' {
        Mock Get-UntypedIssue { [pscustomobject]@{ Repository = 'example/project'; Issue = @() } }

        & $script:Command -ClosedDays 0 | Should-BeString 'untyped-issue: OK, every open issue of example/project has a type.'
    }

    It 'lists each issue without a type and exits with 1' {
        Mock Get-UntypedIssue {
            [pscustomobject]@{
                Repository = 'example/project'
                Issue = @([pscustomobject]@{ Number = 4; Title = 'A title'; State = 'closed'; Url = 'https://example.test/4' })
            }
        }

        $output = @(& $script:Command)

        $LASTEXITCODE | Should-Be 1
        $output | Should-BeCollection @('#4 (closed): A title (https://example.test/4)', 'untyped-issue: 1 without a type in example/project. Set one with: gh issue edit <number> --type <type>')
    }

    It 'exits with 2 when the search fails, and not with the 0 of no finding' {
        $run = Invoke-ChildScript $script:Command @('-Repository', 'no-owner')

        $run.ExitCode | Should-Be 2
        ($run.Line -join ' ') | Should-BeLikeString "untyped-issue: the search failed: The repository 'no-owner' is not of the form owner/name."
    }
}
