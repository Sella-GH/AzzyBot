#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'InvokeLocalCheckTestHelpers.ps1')
}

Describe 'A run of Invoke-LocalCheck.ps1' {
    It 'writes a stamp and pushes the branch after a passed run' {
        $repository = New-CheckRepository
        $run = Invoke-Check $repository @('-Push')
        $run.ExitCode | Should-Be 0 -Because $run.Text
        $run.Text | Should-BeLikeString '*Local check OK.*Stamp written: *Pushed * to feature on origin.*'
        Test-Pushed $repository | Should-BeTrue
    }

    It 'pushes nothing and leaves no stamp after a skip that the project does not allow' {
        $repository = New-CheckRepository 'SKIP'
        $run = Invoke-Check $repository @('-Push')
        $run.ExitCode | Should-Be 1
        $run.Text | Should-BeLikeString '*1 step(s) did not run: Own.*No stamp: 1 step(s) did not pass: Own.*Not pushed: the run wrote no stamp.*'
        Test-Pushed $repository | Should-BeFalse
        @(Get-ChildItem -LiteralPath (Join-Path $repository '.git/local-check') -File) | Should-BeCollection -Count 0
        (Invoke-Check $repository @('-PostStatus')).Text | Should-BeLikeString '*No status posted: the local check has not passed*'
    }

    It 'pushes after a skip that the project allows, and names the step' {
        $repository = New-CheckRepository 'SKIP' 'it needs a device'
        $run = Invoke-Check $repository @('-Push')
        $run.ExitCode | Should-Be 0 -Because $run.Text
        $run.Text | Should-BeLikeString '*1 step(s) did not run: Own.*Skipped, so name it in the pull request: Own.*'
        Test-Pushed $repository | Should-BeTrue
    }

    It 'pushes nothing when only a run in another worktree wrote a stamp for the commit' {
        $repository = New-CheckRepository -Action @'
$folder = Join-Path $Context.Root '.git/local-check'
        $null = New-Item -ItemType Directory -Path $folder -Force
        $head = git -C $Context.Root rev-parse HEAD
        @{ tree = 'x'; head = $head; base = 'main'; parts = @(); pester = @(); skipped = @(); kept = @(); passedAt = '2026-01-02T03:04:05+00:00'; steps = @() } | ConvertTo-Json -Depth 3 | Set-Content (Join-Path $folder "$head.json")
        [pscustomobject]@{ Status = 'SKIP'; Detail = '' }
'@.Insert(0, 'param($Context) ')
        $run = Invoke-Check $repository @('-Push')
        $run.ExitCode | Should-Be 1
        $run.Text | Should-BeLikeString '*Not pushed: the run wrote no stamp.*'
        Test-Pushed $repository | Should-BeFalse
        # A failed run says that the commit is bad, so it takes that stamp away too
        (Invoke-Check $repository @('-Strict')).ExitCode | Should-Be 1
        @(Get-ChildItem -LiteralPath (Join-Path $repository '.git/local-check') -File) | Should-BeCollection -Count 0
    }

    It 'passes on the base branch and on another one in a repository without a remote, and refuses -Push and -PostStatus' {
        $repository = New-CheckRepository
        git -C $repository remote remove origin
        foreach ($branch in 'feature', 'main')
        {
            git -C $repository checkout --quiet $branch
            if ($branch -eq 'main')
            {
                git -C $repository merge --quiet feature
            }
            $run = Invoke-Check $repository
            $run.ExitCode | Should-Be 0 -Because $run.Text
            $run.Text | Should-BeLikeString '*against main*Local check OK.*Stamp written: *'
        }
        $push = Invoke-Check $repository @('-Push')
        $push.ExitCode | Should-Be 1
        $push.Text | Should-BeLikeString '*Not pushed: the repository has no remote*'
        $push.Text | Should-NotBeLikeString '*==>*'
        $status = Invoke-Check $repository @('-PostStatus')
        $status.ExitCode | Should-Be 1
        $status.Text | Should-BeLikeString '*No status posted: the repository has no remote*'
    }
}
