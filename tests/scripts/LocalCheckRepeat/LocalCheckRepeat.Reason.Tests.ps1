#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }
# test-graph: allow-file - The names of real scripts are files that the tests write to a repository of their own.

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'LocalCheckRepeatTestHelpers.ps1')
}

Describe 'The reasons of Get-LocalCheckRepeat to keep nothing' {
    BeforeEach {
        Initialize-RepeatTest
        Mock -ModuleName LocalCheckRepeat Get-LocalCheckVersion { $script:Version }
    }

    AfterEach {
        $env:CI = $script:SavedCI
    }

    It 'runs everything <Case>' -ForEach @(
        @{
            Case = 'after a change without a path rule'
            Prepare = { Add-Correction $repository @('unknown/x.dat') }
            Reason = 'a path without a rule changed since *'
        }
        @{
            Case = 'after a change of a module of the local check'
            Prepare = { Add-Correction $repository @('scripts/LocalCheckRun.psm1') }
            Reason = 'the local check or its tools changed since *'
        }
        @{
            Case = 'after a change of the project module'
            Prepare = { Add-Correction $repository @('scripts/LocalCheckProject.psm1') }
            Reason = 'the local check or its tools changed since *'
        }
        @{
            Case = 'after a change of the entry point'
            Prepare = { Add-Correction $repository @('scripts/Invoke-LocalCheck.ps1') }
            Reason = 'the local check or its tools changed since *'
        }
        @{
            Case = 'after a change of a module that the entry point uses'
            Prepare = { Add-Correction $repository @('scripts/Core.psm1') }
            Reason = 'the local check or its tools changed since *'
        }
        @{
            Case = 'after a change of the script that runs the tests on Linux'
            Prepare = { Add-Correction $repository @('scripts/Invoke-ScriptTest.ps1') }
            Reason = 'the local check or its tools changed since *'
        }
        @{
            Case = 'after a change of the pins of the tools'
            Prepare = { Add-Correction $repository @('scripts/tool-pins.json') }
            Reason = 'the local check or its tools changed since *'
        }
        @{
            Case = 'after a change of the pins of the project'
            Prepare = { Add-Correction $repository @('scripts/tool-pins-project.json') }
            Reason = 'the local check or its tools changed since *'
        }
        @{
            Case = 'when main brings a change of the local check'
            Prepare = { Update-FromMain $repository { Add-RepositoryCommit $repository @('scripts/LocalCheckRun.psm1') } }
            Reason = 'the local check or its tools changed since *'
        }
        @{
            Case = 'when git no longer has the merge base of the results'
            Prepare = {
                $file = Get-LocalCheckResultPath -Root $repository -Branch feature
                $mergeBase = git -C $repository merge-base origin/main HEAD
                [System.IO.File]::WriteAllText($file, [System.IO.File]::ReadAllText($file).Replace($mergeBase, 'b' * 40))
            }
            Reason = 'git could not compare * with this commit'
        }
        @{
            Case = 'with another version of a program'
            Prepare = { $script:Version = @('PowerShell 2') }
            Reason = 'a program has another version'
        }
        @{ Case = 'in CI'; Prepare = { $env:CI = 'true' }; Reason = 'a run in CI starts from nothing' }
        @{
            Case = 'when the results cannot be read'
            Prepare = {
                Set-Content -LiteralPath (Get-LocalCheckResultPath -Root $repository -Branch feature) -Value '{ "form": 1'
            }
            Reason = 'the branch has no readable results of an earlier run'
        }
        @{
            Case = 'when git no longer has the commit of the results'
            Prepare = {
                $file = Get-LocalCheckResultPath -Root $repository -Branch feature
                $text = [System.IO.File]::ReadAllText($file).Replace((Get-Head $repository), 'b' * 40)
                [System.IO.File]::WriteAllText($file, $text)
            }
            Reason = 'git could not compare bbbbbbbbbbbb with this commit'
        }
        @{
            Case = 'on another branch at the same commit'
            Prepare = { git -C $repository checkout --quiet -b second }
            Reason = 'the branch has no readable results of an earlier run'
        }
        @{
            Case = 'on a detached HEAD'
            Prepare = { git -C $repository checkout --quiet --detach }
            Reason = 'HEAD is detached'
        }
        @{
            Case = 'with uncommitted changes, which no comparison of commits shows'
            Prepare = { Set-RepositoryFile $repository 'src/a.cs' 'open' }
            Reason = 'the working tree holds uncommitted changes'
        }
    ) {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository @{ 'actionlint' = $null }
        . $Prepare
        $repeat = Invoke-FakeRun $repository
        $repeat.Reason | Should-BeLikeString $Reason
        $repeat.Kept | Should-BeCollection -Count 0
        $repeat.Part | Should-ContainCollection $Everything
    }
}
