#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'LocalCheckRepeatTestHelpers.ps1')
}

Describe 'The options of a run for Get-LocalCheckRepeat' {
    BeforeEach {
        Initialize-RepeatTest
        Mock -ModuleName LocalCheckRepeat Get-LocalCheckVersion { $script:Version }
    }

    AfterEach {
        $env:CI = $script:SavedCI
    }

    It 'runs everything against another base with the same merge base' {
        $repository = New-FeatureRepository $Changed
        git -C $repository push --quiet origin main:refs/heads/lower 2> $null
        $null = Invoke-FakeRun $repository
        (Invoke-FakeRun $repository -Base 'lower').Part | Should-BeCollection $Everything
    }

    It 'runs everything with Full, and starts the results anew' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository
        $full = Invoke-FakeRun $repository @{ 'Build' = $null } -Option @{ Full = $true }
        $full.Part | Should-BeCollection $Everything
        $full.Reason | Should-BeString '-Full was given'
        (Invoke-FakeRun $repository).Part | Should-BeCollection @('build', 'package')
    }

    It 'counts a day from the run of the part, also when a later run kept it' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository @{ 'PSScriptAnalyzer' = $null }
        $null = Invoke-FakeRun $repository
        $now = [System.TimeProvider]::System.GetUtcNow()
        (Invoke-FakeRun $repository -Option @{ Now = $now.AddHours(23) }).Part | Should-BeCollection -Count 0
        (Invoke-FakeRun $repository -Option @{ Now = $now.AddHours(25) }).Part | Should-BeCollection $Everything
    }

    It 'runs a named part again and keeps the others' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository
        (Invoke-FakeRun $repository -RequestedName 'auto,build').Part | Should-BeCollection @('build')
        (Invoke-FakeRun $repository -RequestedName 'all').Kept | Should-BeCollection -Count 0
    }

    It 'runs a part that waits for its name each time that it is named' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository -RequestedName 'auto,slow'
        (Invoke-FakeRun $repository -RequestedName 'auto,slow').Part | Should-BeCollection @('build', 'slow')
    }

    It 'keeps an allowed skip, and runs it again under Strict' {
        $repository = New-FeatureRepository $Changed
        $null = Invoke-FakeRun $repository -SkippedStep 'Build'
        $repeat = Invoke-FakeRun $repository
        $repeat.Part | Should-BeCollection -Count 0
        ($repeat.KeptRow | Where-Object { $_.Step -eq 'Build' }).Status | Should-BeString 'SKIP'
        (Invoke-FakeRun $repository -Option @{ Strict = $true }).Part | Should-BeCollection @('build')
    }

    It 'does not take a skip for a pass that no reason allows' {
        Mock -ModuleName LocalCheckRepeat Save-LocalCheckResult { }
        $repository = New-FeatureRepository @('src/a.cs')
        $state = Get-LocalCheckState -Root $repository
        $common = @{ Definition = $Definition; Root = $repository; Base = 'main' }
        $request = Resolve-LocalCheckRequest @common -Head $state.Head -Part 'auto'
        $repeat = Get-LocalCheckRepeat @common -Request $request -StateBefore $state
        $context = New-TestContext $Definition $repository $request.Part $request.Pester -Repeat $repeat
        $row = [pscustomobject]@{ Step = 'Build'; Status = 'SKIP'; Detail = ''; MaySkip = ''; FailedFile = $null }
        Save-LocalCheckRepeat -Context $context -StateBefore $state -Repeat $repeat -Row $row
        Should-Invoke Save-LocalCheckResult -ModuleName LocalCheckRepeat -Times 1 -Exactly -ParameterFilter {
            $PartResults.Count -eq 0
        }
    }
}
