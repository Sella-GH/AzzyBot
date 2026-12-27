#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'LocalCheckRepeatTestHelpers.ps1')
}

Describe 'Get-LocalCheckRepeat after the branch took over a newer main' {
    BeforeEach {
        Initialize-RepeatTest
        Mock -ModuleName LocalCheckRepeat Get-LocalCheckVersion { $script:Version }
        $script:Repository = New-FeatureRepository $Changed
    }

    AfterEach {
        $env:CI = $script:SavedCI
    }

    It 'keeps everything when no file of the branch changed by the <Way>' -ForEach @(
        @{ Way = 'merge'; Rebase = $false }
        @{ Way = 'rebase'; Rebase = $true }
    ) {
        $null = Invoke-FakeRun $repository
        Update-FromMain $repository { Add-RepositoryCommit $repository @('docs/main.md') } -Rebase:$Rebase
        $repeat = Invoke-FakeRun $repository
        $repeat.Reason | Should-BeEmptyString
        $repeat.Part | Should-BeCollection -Count 0
        Get-KeptPart $repeat | Should-BeCollection $Everything
    }

    It 'keeps everything when main took over the branch as one commit' {
        $null = Invoke-FakeRun $repository
        Add-Correction $repository @('docs/later.md')
        Update-FromMain $repository { git -C $repository cherry-pick --quiet feature~1 }
        $repeat = Invoke-FakeRun $repository
        $repeat.Reason | Should-BeEmptyString
        $repeat.Part | Should-BeCollection -Count 0
    }

    It 'runs the parts of the files that main brought' {
        $null = Invoke-FakeRun $repository
        Update-FromMain $repository { Add-RepositoryCommit $repository @('src/main.cs') }
        # The change of the branch still needs both parts, and the new file touches them
        (Invoke-FakeRun $repository).Part | Should-BeCollection @('build', 'package')
    }

    It 'runs the parts of a file that main changed and the branch put back' {
        $null = Invoke-FakeRun $repository
        Update-FromMain $repository { Add-RepositoryCommit $repository @('src/a.cs') }
        git -C $repository rm --quiet src/a.cs
        git -C $repository commit --quiet --amend --no-edit
        # No file differs from the last run, but the change against main now removes src/a.cs
        (Invoke-FakeRun $repository).Part | Should-BeCollection @('build', 'package')
    }
}
