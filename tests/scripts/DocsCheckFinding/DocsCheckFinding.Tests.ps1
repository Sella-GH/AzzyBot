#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'DocsCheckFinding'
}

Describe 'New-DocsCheckFinding' {
    It 'holds the path, the line, the rule and the message' {
        $finding = New-DocsCheckFinding -Path 'docs/a.md' -LineNumber 3 -Rule 'links' -Message 'text'
        $finding.Path | Should-BeString 'docs/a.md'
        $finding.Line | Should-Be 3
        $finding.Line | Should-HaveType [int]
        $finding.Rule | Should-BeString 'links'
        $finding.Message | Should-BeString 'text'
    }
}
