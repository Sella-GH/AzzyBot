#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }
# test-graph: allow-file - The names of real scripts are files that the tests write to a repository of their own.

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'LocalCheckRepeatTestHelpers.ps1')
}

Describe 'The test folders of Get-LocalCheckRepeat' {
    BeforeEach {
        Initialize-RepeatTest
        Mock -ModuleName LocalCheckRepeat Get-LocalCheckVersion { $script:Version }
    }

    AfterEach {
        $env:CI = $script:SavedCI
    }

    It 'repeats a failed folder without the others' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository @{ 'Pester' = @("$Lib/Lib.Tests.ps1") }
        Add-Correction $repository @('docs/a.md')
        $repeat = Invoke-FakeRun $repository
        $repeat.Part | Should-BeCollection @('pester')
        $repeat.Pester | Should-BeCollection @($Lib)
        $repeat.Linux | Should-BeCollection -Count 0
        @($repeat.Kept | Where-Object { $_.Part -eq 'pester' }).Folder | Should-BeCollection @($Other)
    }

    It 'repeats every folder when the step cannot say which failed' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository @{ 'Pester' = $null }
        (Invoke-FakeRun $repository).Pester | Should-BeCollection @($Lib, $Other)
    }

    It 'repeats a folder on Linux that passed on this system only' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository @{ 'Script tests on Linux' = @("$Other/Other.Tests.ps1") }
        $repeat = Invoke-FakeRun $repository
        $repeat.Part | Should-BeCollection @('linux')
        $repeat.Pester | Should-BeCollection -Count 0
        $repeat.Linux | Should-BeCollection @($Other)
    }

    It 'repeats the folders on Linux after a skip that is allowed there' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository -SkippedStep 'Script tests on Linux'
        $repeat = Invoke-FakeRun $repository
        $repeat.Part | Should-BeCollection @('linux')
        $repeat.Linux | Should-BeCollection @($Lib, $Other)
    }

    It 'runs the folder of a corrected script on both systems and keeps the others' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository
        Add-Correction $repository @('scripts/Other.psm1')
        $repeat = Invoke-FakeRun $repository
        $repeat.Part | Should-BeCollection @('powershell', 'pester', 'linux')
        $repeat.Pester | Should-BeCollection @($Other)
        $repeat.Linux | Should-BeCollection @($Other)
    }

    It 'runs a folder that reads the repository after every change of a script' {
        $repository = New-FeatureRepository ($Changed + 'tests/scripts/Lib/Lib.Tests.ps1')
        $read = 'Import-Module (Join-Path $script:Scripts ''Lib.psm1''); Get-ChildItem $script:Root'
        Set-RepositoryFile $repository 'tests/scripts/Lib/Lib.Tests.ps1' $read
        git -C $repository commit --quiet --all --message reads
        $null = Invoke-FakeRun $repository
        Add-Correction $repository @('docs/a.md')
        (Invoke-FakeRun $repository).Part | Should-BeCollection -Count 0
        Add-Correction $repository @('scripts/Other.psm1')
        $repeat = Invoke-FakeRun $repository
        $repeat.Pester | Should-BeCollection @($Lib, $Other)
        $repeat.Linux | Should-BeCollection @($Lib, $Other)
    }

    It 'runs a folder that only a document asks for on this system alone' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository
        Add-Correction $repository @('docs/asks/a.md')
        $repeat = Invoke-FakeRun $repository
        $repeat.Part | Should-BeCollection @('pester')
        $repeat.Pester | Should-BeCollection @($Lib)
    }

    It 'splits a run of every folder into its folders' {
        $repository = New-FeatureRepository @('.gitattributes')
        $null = Invoke-FakeRun $repository @{ 'Pester' = @("$Lib/Lib.Tests.ps1") }
        $repeat = Invoke-FakeRun $repository
        $repeat.Part | Should-BeCollection @('pester')
        $repeat.Pester | Should-BeCollection @($Lib)
        @($repeat.Kept | Where-Object { $_.Part -eq 'docs' -and $_.Folder }).Folder |
            Should-BeCollection @('tests/scripts/PathGlob')
    }

    It 'keeps the one name for every folder when all of them run' {
        $repository = New-FeatureRepository @('.gitattributes')
        $null = Invoke-FakeRun $repository @{ 'Pester' = $null; 'Documentation check tests' = $null }
        $repeat = Invoke-FakeRun $repository
        $repeat.Part | Should-BeCollection @('docs', 'pester')
        $repeat.Pester | Should-BeCollection @('tests/scripts')
    }

    It 'runs every folder together when a test lies in tests/scripts itself' {
        $repository = New-FeatureRepository @('.gitattributes', 'tests/scripts/Own.Tests.ps1')
        $null = Invoke-FakeRun $repository @{ 'PSScriptAnalyzer' = $null }
        (Invoke-FakeRun $repository).Pester | Should-ContainCollection 'tests/scripts'
    }

    It 'forgets the folders when all of them ran together and failed' {
        $repository = New-FeatureRepository @('.gitattributes')
        $null = Invoke-FakeRun $repository
        Add-Correction $repository @('tests/scripts/Own.Tests.ps1')
        $null = Invoke-FakeRun $repository @{ 'Pester' = $null }
        git -C $repository rm --quiet tests/scripts/Own.Tests.ps1
        git -C $repository commit --quiet --message single
        (Invoke-FakeRun $repository).Pester | Should-BeCollection @('tests/scripts')
    }
}
