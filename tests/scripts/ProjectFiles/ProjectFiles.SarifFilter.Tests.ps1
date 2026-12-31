#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    $script:HasFilter = Test-Path -LiteralPath (Join-Path $PSScriptRoot '../../../.github/codeql/sarif-filter.txt')
}

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'SarifFilter'
}

Describe 'The SARIF filter of the project' {
    It 'reads without an error' -Skip:(-not $HasFilter) {
        Read-SarifFilter -Path (Join-Path $PSScriptRoot '../../../.github/codeql/sarif-filter.txt') | Should-NotBeNull
    }
}
