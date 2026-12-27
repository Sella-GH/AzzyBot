#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'PowerShellCheckTestHelpers.ps1')
}

Describe 'Test-PowerShell.ps1' {
    It 'passes a file that is clean and formatted' {
        $run = Invoke-Check (New-AnalyzerRepository 'ps-clean' "$($script:Head)`nWrite-Output 'a'")
        $run.ExitCode | Should-Be 0 -Because ($run.Line -join "`n")
    }

    It 'fails a file that breaks a rule of our own and names the line' {
        $run = Invoke-Check (New-AnalyzerRepository 'ps-own' "$($script:Head)`nNew-Item -Path 'b' | Out-Null")
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        @($run.Line -match 'a\.ps1:9: \[AvoidOutNull\] ') | Should-BeCollection -Count 1
    }

    It 'fails a file with a finding and names the rule' {
        $run = Invoke-Check (New-AnalyzerRepository 'ps-finding' 'Write-Output "a";')
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        ($run.Line -join "`n") | Should-MatchString 'a\.ps1:1: \[PSAvoidSemicolonsAsLineTerminators\]'
    }

    It 'fails a file that does not parse and names the line' {
        $run = Invoke-Check (New-AnalyzerRepository 'ps-parse' "function Get-A`n{`n    return 1 +`n}")
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        @($run.Line -match 'a\.ps1:3: \[ExpectedValueExpression\] ') | Should-BeCollection -Count 1
    }

    It 'fails a file that is not formatted, and -Fix formats it' {
        $repository = New-AnalyzerRepository 'ps-format' "$($script:Head)`nfunction Write-A {`n    Write-Output 1`n}"
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        $run = Invoke-Check $repository @('-Fix')
        # The finding of the brace went with the rewrite, so the run that removed it passes
        $run.ExitCode | Should-Be 0 -Because ($run.Line -join "`n")
        $run.Line | Should-ContainCollection 'a.ps1: reformatted'
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 0 -Because ($run.Line -join "`n")
    }

    It 'fails with -Fix for a finding that the formatter leaves, with its line after the rewrite' {
        $content = "$($script:Head)`nfunction Write-A {`n    New-Item -Path 'b' | Out-Null`n}"
        $run = Invoke-Check (New-AnalyzerRepository 'ps-left' $content) @('-Fix')
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        # The brace moved to a line of its own, which pushes the finding from line 10 to 11
        @($run.Line -cmatch '^a\.ps1:\d+: ') |
            Should-BeCollection -Count 1 -Because ($run.Line -join "`n")
        @($run.Line -cmatch '^a\.ps1:11: \[AvoidOutNull\] ') | Should-BeCollection -Count 1
    }

    It 'keeps the finding of a file that -Fix does not rewrite' {
        $repository = New-AnalyzerRepository 'ps-kept' "$($script:Head)`nfunction Write-A {`n    Write-Output 1`n}"
        Set-RepositoryFile $repository 'b.ps1' "$($script:Head)`nNew-Item -Path 'b' | Out-Null"
        $run = Invoke-Check $repository @('-Fix')
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        @($run.Line -cmatch '^[ab]\.ps1:\d+: ') |
            Should-BeCollection -Count 1 -Because ($run.Line -join "`n")
        @($run.Line -cmatch '^b\.ps1:9: \[AvoidOutNull\] ') | Should-BeCollection -Count 1
    }

    It 'checks a repository whose settings file has no ExcludeRules' {
        $repository = New-AnalyzerRepository 'ps-no-exclusion' "$($script:Head)`nWrite-Output 'a'"
        Set-RepositoryFile $repository 'PSScriptAnalyzerSettings.psd1' @(
            '@{'
            '    Rules = @{'
            '        PSAvoidSemicolonsAsLineTerminators = @{ Enable = $true }'
            '        PSUseCorrectCasing = @{ Enable = $true }'
            '    }'
            '}'
        )
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 0 -Because ($run.Line -join "`n")
        Set-RepositoryFile $repository 'a.ps1' "$($script:Head)`nWrite-Output 'a';"
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        @($run.Line -cmatch '^a\.ps1:9: \[PSAvoidSemicolonsAsLineTerminators\] ') | Should-BeCollection -Count 1
    }
}
