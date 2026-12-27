#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'ConventionWaiver'

    # Built here, so that this file holds no waiver
    $script:Allow = 'conventions-check:' + ' allow'
}

Describe 'Get-ConventionWaiver' {
    It 'returns the line, the rule and whether a reason follows, also before the end of a comment' {
        $waiver = @(Get-ConventionWaiver -Lines "// $Allow Dash - quoted", "<!-- $Allow dash -->", 'code')

        $waiver.Line | Should-BeCollection @(1, 2)
        $waiver.Rule | Should-BeCollection @('dash', 'dash')
        $waiver.HasReason | Should-BeCollection @($true, $false)
    }
}

Describe 'Test-ConventionWaived' {
    It 'silences the rule on the line of the waiver and the next one, when it has a reason' {
        $waiver = @(Get-ConventionWaiver -Lines 'x', "// $Allow dash - quoted", 'y', 'z')

        Test-ConventionWaived -Waiver $waiver -Rule 'dash' -LineNumber 2 | Should-BeTrue
        Test-ConventionWaived -Waiver $waiver -Rule 'dash' -LineNumber 3 | Should-BeTrue
        Test-ConventionWaived -Waiver $waiver -Rule 'dash' -LineNumber 4 | Should-BeFalse
        Test-ConventionWaived -Waiver $waiver -Rule 'dash' -LineNumber 9 -AlsoLine 3 | Should-BeTrue
        Test-ConventionWaived -Waiver $waiver -Rule 'sentence-case' -LineNumber 3 | Should-BeFalse
    }

    It 'silences nothing without a reason or without a waiver' {
        Test-ConventionWaived -Waiver @(Get-ConventionWaiver -Lines "// $Allow dash") -Rule 'dash' -LineNumber 1 |
            Should-BeFalse
        Test-ConventionWaived -Waiver @() -Rule 'dash' -LineNumber 1 | Should-BeFalse
    }
}
