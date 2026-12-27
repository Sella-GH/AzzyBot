#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')

    # The check runs the analyser, which can hang or crash and is then repeated, so one run of it analyses all samples
    $repository = New-Repository 'rules' @{
        'nested.psm1' = @(
            'function Get-A'
            '{'
            '    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(''AvoidOutNull'', '''', Justification = ''a sample'')]'
            '    param()'
            '    New-Item a | Out-Null'
            '}'
            'function Get-B'
            '{'
            '    1 | ForEach-Object { if ($_) { $_ | Out-Null } }'
            '}'
            'Set-StrictMode -Version Latest'
            '$ErrorActionPreference = ''Stop'''
            'Export-ModuleMember -Function Get-A, Get-B'
        )
        'broken.ps1' = @('function {', '    New-Item a | Out-Null')
        'inline.ps1' = @('function Get-C([object]$A)', '{', '}')
        'aliases.ps1' = @('1 | foreach { $_ } | where { $_ } | % { $_ }')
        'whole.ps1' = @(
            '[Diagnostics.CodeAnalysis.SuppressMessageAttribute(''UseStrictMode'', '''', Justification = ''a sample'')]'
            '[Diagnostics.CodeAnalysis.SuppressMessageAttribute(''AvoidTypographicQuote'', '''', Justification = ''a sample'')]'
            'param()'
            "# $([char]0x2019)"
        )
    }
    Copy-Item -LiteralPath (Join-Path $script:Root 'PSScriptAnalyzerSettings.psd1') -Destination $repository
    $script:Found = @(
        (Invoke-ChildScript (Join-Path $script:Scripts 'Test-PowerShell.ps1') @('-Path', $repository)).Line
    )
    # Pester cannot delete the read-only objects of a repository that the block of all tests made
    Remove-Item -LiteralPath $repository -Recurse -Force
}

Describe 'Measure-PowerShellRule' {
    It 'names the line and the rule of a finding, once also inside a script block, and leaves out what a function suppresses' {
        # The rules of the analyser itself start with PS
        @($script:Found -cmatch '^nested\.psm1:\d+: \[(Avoid|Use)') | Should-BeCollection -Count 1
        @($script:Found -cmatch '^nested\.psm1:9: \[AvoidOutNull\] ') | Should-BeCollection -Count 1
    }

    It 'reports beside a parameter behind the name, which the settings switch on' {
        @($script:Found -cmatch '^inline\.ps1:1: \[PSUseConsistentParametersKind\] ') | Should-BeCollection -Count 1
    }

    It 'reports beside the errors of a file that does not parse' {
        @($script:Found -cmatch '^broken\.ps1:2: \[AvoidOutNull\] ') | Should-BeCollection -Count 1
        @($script:Found -cmatch '^broken\.ps1:\d+: \[Missing').Count | Should-BeGreaterThan 0
    }

    It 'leaves out what the parameters of a script suppress, also where the finding is about the file' {
        @($script:Found -cmatch '^whole\.ps1:\d+: \[(UseStrictMode|AvoidTypographicQuote)\]') |
            Should-BeCollection -Count 0
        @($script:Found -cmatch '^whole\.ps1:1: \[UseRequiredVersion\] ') | Should-BeCollection -Count 1
    }

    It 'knows the aliases of PowerShell inside the analyser and takes them for no program' {
        @($script:Found -cmatch '^aliases\.ps1:\d+: \[PSAvoidUsingCmdletAliases\]').Count | Should-BeGreaterThan 0
        @($script:Found -cmatch '^aliases\.ps1:\d+: \[UseNativeErrorAction\]') | Should-BeCollection -Count 0
    }

    It 'returns nothing for a script block inside a file, because the file holds it' {
        Import-ScriptModule 'PowerShellRules'
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput(
            '& { New-Item a | Out-Null }', [ref]$tokens, [ref]$errors)
        $nested = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.ScriptBlockAst] -and
                $node.Parent }, $true)
        @(Measure-PowerShellRule -ScriptBlockAst $nested) | Should-BeCollection -Count 0
    }

    It 'names a rule that fails and the file, and keeps the error' {
        Import-ScriptModule 'PowerShellRules'
        Mock -ModuleName PowerShellRules Find-AvoidCommaReturnFinding { throw 'boom' }
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput('1', [ref]$tokens, [ref]$errors)
        $failure = { Measure-PowerShellRule -ScriptBlockAst $ast } | Should-Throw -ExceptionMessage 'Rule AvoidCommaReturn failed on *: boom'
        $failure.Exception.InnerException.Message | Should-BeString 'boom'
    }

    It 'names one function of a module for each rule, and each rule once' {
        Import-ScriptModule 'PowerShellRules'
        $functions = @(Get-ChildItem -LiteralPath $script:Scripts -Filter 'PowerShellRule?*.psm1' |
                Where-Object { $_.BaseName -notin 'PowerShellRules', 'PowerShellRuleContext' } |
                ForEach-Object { (Import-Module $_.FullName -PassThru -Force).ExportedFunctions.Keys })
        $listed = @(& (Get-Module PowerShellRules) { $script:Rules })
        @($listed | ForEach-Object { "Find-${_}Finding" } | Sort-Object) |
            Should-BeCollection @($functions | Sort-Object)
    }
}
