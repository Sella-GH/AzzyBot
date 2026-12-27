#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'LocalCheckRepeatTestHelpers.ps1')
}

Describe 'Save-LocalCheckRepeat' {
    BeforeEach {
        Initialize-RepeatTest
        Mock -ModuleName LocalCheckRepeat Get-LocalCheckVersion { $script:Version }
        $script:Repository = New-FeatureRepository @('src/a.cs')
    }

    AfterEach {
        $env:CI = $script:SavedCI
    }

    It 'saves nothing when <Case>' -ForEach @(
        @{ Case = 'the run left a file'; During = { Set-RepositoryFile $Repository 'left.txt' 'x' } }
        @{ Case = 'HEAD moved during the run'; During = { Add-RepositoryCommit $Repository @('docs/b.md') } }
        @{ Case = 'the branch changed during the run'; During = { git -C $Repository checkout --quiet -b other } }
    ) {
        $null = Invoke-FakeRun $Repository -During $During
        (Get-LocalCheckResult -Root $Repository -Branch feature).parts | Should-BeCollection -Count 0
        Test-Path -LiteralPath (Get-LocalCheckResultPath -Root $Repository -Branch other) | Should-BeFalse
    }

    It 'takes an old pass back when a later run cannot save its results, <Case>' -ForEach @(
        @{ Case = 'with -Full'; Run = @{ Option = @{ Full = $true } } }
        @{ Case = 'with a named part'; Run = @{ RequestedName = 'build' } }
    ) {
        $null = Invoke-FakeRun $Repository
        (Invoke-FakeRun $Repository).Part | Should-BeCollection -Count 0
        $left = Join-Path $Repository 'left.txt'
        $null = Invoke-FakeRun $Repository @{ 'Build' = $null } @Run -During { Set-Content -LiteralPath $left -Value 'x' }
        Remove-Item -LiteralPath $left
        (Invoke-FakeRun $Repository).Part | Should-BeCollection @('build')
    }

    It 'leaves the stamps alone, so a failed run is never taken for a passed one' {
        $null = Invoke-FakeRun $Repository @{ 'Build' = $null }
        Get-LocalCheckStamp -Root $Repository -Commit (Get-Head $Repository) | Should-BeNull
        @(Get-ChildItem -LiteralPath (Join-Path $Repository '.git/local-check') -File) | Should-BeCollection -Count 0
    }

    It 'gives two worktrees the results of their own branches' {
        $worktree = "$Repository-worktree"
        git -C $Repository worktree add --quiet -b second $worktree 2> $null
        $null = Invoke-FakeRun $Repository
        $other = Invoke-FakeRun $worktree @{ 'Build' = $null }
        $other.Part | Should-BeCollection @('build')
        (Invoke-FakeRun $Repository).Part | Should-BeCollection -Count 0
        (Invoke-FakeRun $worktree).Part | Should-BeCollection @('build')
    }
}
