#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }
# These tests read the files of the project and check no script, so a change of any file can fail them.

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckDefinition', 'LocalCheckParts', 'LocalCheckTestGraph'
}

Describe 'The project module' {
    It 'has a rule for every path that git tracks, so that no known path falls back to every part' {
        $definition = Get-LocalCheckDefinition -Root $Root
        $unmatched = @(
            git -C $Root ls-files |
                Where-Object { -not (Get-LocalCheckPathNeed -Definition $definition -Path $_).Matched }
        )
        $unmatched | Should-BeCollection @()
    }
}

Describe 'The test graph' {
    BeforeAll {
        $script:Graph = Get-LocalCheckScriptGraph -Root $Root
    }

    It 'parses every file' {
        $Graph.Valid | Should-BeTrue
        $Graph.Node.Count | Should-BeGreaterThan 100
    }

    It 'has no test that hides the name of a script from it, and no waiver that nothing needs' {
        $problem = @(Get-LocalCheckGraphProblem -Graph $Graph)
        $problem | Should-BeCollection -Count 0 -Because ($problem -join "`n")
    }
}
