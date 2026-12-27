#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }
# test-graph: allow-file - The names of real scripts are files that the tests write to a repository of their own.

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'LocalCheckRepeatTestHelpers.ps1')
}

Describe 'Get-LocalCheckRepeat' {
    BeforeEach {
        Initialize-RepeatTest
        Mock -ModuleName LocalCheckRepeat Get-LocalCheckVersion { $script:Version }
    }

    AfterEach {
        $env:CI = $script:SavedCI
    }

    Context 'after a failed run' {
        It 'runs everything the first time and says why' {
            $repeat = Invoke-FakeRun (New-FeatureRepository $Changed)
            $repeat.Part | Should-BeCollection $Everything
            $repeat.Pester | Should-BeCollection @($Lib, $Other)
            $repeat.Kept | Should-BeCollection -Count 0
            $repeat.Reason | Should-BeString 'the branch has no readable results of an earlier run'
        }

        It 'repeats a failed part alone, after a correction and without one' {
            $repository = New-FeatureRepository $Changed
            $first = Get-Head $repository
            $null = Invoke-FakeRun $repository @{ 'PSScriptAnalyzer' = $null }
            $same = Invoke-FakeRun $repository @{ 'PSScriptAnalyzer' = $null }
            $same.Part | Should-BeCollection @('powershell')
            Add-Correction $repository @('docs/a.md')
            $repeat = Invoke-FakeRun $repository
            $repeat.Reason | Should-BeEmptyString
            $repeat.Part | Should-BeCollection @('powershell')
            $repeat.Pester | Should-BeCollection -Count 0
            $repeat.Linux | Should-BeCollection -Count 0
            Get-KeptPart $repeat | Should-BeCollection @('workflows', 'pester', 'linux', 'build', 'package')
            @($repeat.Kept.Commit | Select-Object -Unique) | Should-BeCollection @($first)
            $repeat.KeptRow.Step | Should-BeCollection @(
                'Workflow triggers', 'Workflow form', 'actionlint', 'zizmor', 'Workflow pins',
                'Pester', 'Script tests on Linux', 'Build', 'Pack')
            $repeat.KeptRow[0].Detail | Should-BeString "kept from $($first.Substring(0, 12)): done"
        }

        It 'runs a passed part again that the correction touches' {
            $repository = New-FeatureRepository $Changed
            $null = Invoke-FakeRun $repository @{ 'actionlint' = $null }
            Add-Correction $repository @('.github/workflows/ci.yml', 'src/a.cs')
            (Invoke-FakeRun $repository).Part | Should-BeCollection @('workflows', 'build', 'package')
        }

        It 'repeats nothing but the steps without a part when only one of them failed' {
            $repository = New-FeatureRepository $Changed
            $null = Invoke-FakeRun $repository @{ 'Documentation check' = $null }
            Add-Correction $repository @('docs/a.md')
            (Invoke-FakeRun $repository).Part | Should-BeCollection -Count 0
        }

        It 'brings the part that a failed one needs' {
            $repository = New-FeatureRepository $Changed
            $null = Invoke-FakeRun $repository @{ 'Pack' = $null }
            (Invoke-FakeRun $repository).Part | Should-BeCollection @('build', 'package')
        }

        It 'does not trust a part that passed after the failure of one that it needs' {
            $repository = New-FeatureRepository $Changed
            $null = Invoke-FakeRun $repository @{ 'Build' = $null }
            (Invoke-FakeRun $repository).Part | Should-BeCollection @('build', 'package')
        }

        It 'compares the files, so an amended commit works like a new one' {
            $repository = New-FeatureRepository $Changed
            $null = Invoke-FakeRun $repository @{ 'PSScriptAnalyzer' = $null }
            Add-Correction $repository @('docs/a.md') -Amend
            (Invoke-FakeRun $repository).Part | Should-BeCollection @('powershell')
        }
    }

    Context 'after a second run' {
        It 'carries a result from the second run to a third, with the commit on which it ran' {
            $repository = New-FeatureRepository $Changed
            $first = Get-Head $repository
            $null = Invoke-FakeRun $repository @{ 'PSScriptAnalyzer' = $null; 'Pester' = @("$Lib/Lib.Tests.ps1") }
            Add-Correction $repository @('docs/a.md')
            $second = Get-Head $repository
            $null = Invoke-FakeRun $repository @{ 'PSScriptAnalyzer' = $null }
            Add-Correction $repository @('docs/b.md')
            $repeat = Invoke-FakeRun $repository
            $repeat.Part | Should-BeCollection @('powershell')
            ($repeat.Kept | Where-Object { $_.Part -eq 'build' }).Commit | Should-BeString $first
            $folders = @($repeat.Kept | Where-Object { $_.Part -eq 'pester' -and $_.Folder })
            $folders.Folder | Should-BeCollection @($Lib, $Other)
            $folders.Commit | Should-BeCollection @($second, $first)
        }

        It 'forgets the old pass of a part that failed since' {
            $repository = New-FeatureRepository $Changed
            $null = Invoke-FakeRun $repository
            Add-Correction $repository @('src/a.cs')
            $null = Invoke-FakeRun $repository @{ 'Build' = $null }
            Add-Correction $repository @('docs/a.md')
            (Invoke-FakeRun $repository).Part | Should-BeCollection @('build', 'package')
        }

        It 'forgets the old pass of a part when one that it needs fails without a change' {
            $repository = New-FeatureRepository $Changed
            $null = Invoke-FakeRun $repository
            $null = Invoke-FakeRun $repository @{ 'Build' = $null } -RequestedName 'auto,build'
            (Invoke-FakeRun $repository).Part | Should-BeCollection @('build', 'package')
        }

        It 'lets a named part add its result to the others' {
            $repository = New-FeatureRepository $Changed
            $null = Invoke-FakeRun $repository @{ 'PSScriptAnalyzer' = $null }
            (Invoke-FakeRun $repository -RequestedName 'powershell').Part | Should-BeCollection @('powershell')
            (Invoke-FakeRun $repository).Part | Should-BeCollection -Count 0
        }
    }
}

Describe 'Format-LocalCheckRepeat' {
    It 'says why nothing is kept' {
        Format-LocalCheckRepeat -Repeat ([pscustomobject]@{ Reason = 'HEAD is detached'; Kept = @() }) |
            Should-BeCollection @('Nothing is kept from an earlier run: HEAD is detached.')
    }

    It 'lists the kept parts with their commits and counts the test folders' {
        $kept = @(
            [pscustomobject]@{ Part = 'build'; Folder = ''; Commit = 'a' * 40 }
            [pscustomobject]@{ Part = 'pester'; Folder = 'tests/scripts/A'; Commit = 'a' * 40 }
            [pscustomobject]@{ Part = 'linux'; Folder = 'tests/scripts/A'; Commit = 'a' * 40 }
            [pscustomobject]@{ Part = 'linux'; Folder = 'tests/scripts/B'; Commit = 'a' * 40 }
        )
        Format-LocalCheckRepeat -Repeat ([pscustomobject]@{ Reason = ''; Kept = $kept }) | Should-BeCollection @(
            'Kept from earlier runs, each with its commit: build (aaaaaaaaaaaa)'
            'Kept test folders: 1 on this system and 2 on Linux'
        )
    }

    It 'says nothing when there is nothing to keep and no reason' {
        Format-LocalCheckRepeat -Repeat ([pscustomobject]@{ Reason = ''; Kept = @() }) | Should-BeCollection -Count 0
    }
}
