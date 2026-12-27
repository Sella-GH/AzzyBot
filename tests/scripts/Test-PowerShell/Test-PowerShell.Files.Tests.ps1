#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'PowerShellCheckTestHelpers.ps1')
}

Describe 'Test-PowerShell.ps1' {
    It 'analyses a file whose name holds brackets' {
        $repository = New-AnalyzerRepository 'ps-brackets' "$($script:Head)`nWrite-Output 'a'"
        Set-RepositoryFile $repository '[b].ps1' 'Write-Output "a";'
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        ($run.Line -join "`n") | Should-MatchString '\[b\]\.ps1:1: \[PSAvoidSemicolonsAsLineTerminators\]'
    }

    It 'analyses each of two files whose names differ only in their capital letters' {
        $repository = New-AnalyzerRepository 'ps-capitals' 'Write-Output "a";'
        # The index takes both names on every system, and the file is one or two on disk
        # test-graph: allow-data - The names are files of a repository of the test.
        git -C $repository update-index --add --cacheinfo "100644,$(git -C $repository rev-parse HEAD:a.ps1),A.ps1"
        Set-RepositoryFile $repository 'A.ps1' 'Write-Output "a";'
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        @($run.Line -cmatch '^a\.ps1:1: \[PSAvoidSemicolonsAsLineTerminators\]') | Should-BeCollection -Count 1
        @($run.Line -cmatch '^A\.ps1:1: \[PSAvoidSemicolonsAsLineTerminators\]') | Should-BeCollection -Count 1
    }

    It 'reports each file once and in the order of the names, whichever process has checked it' {
        $repository = New-AnalyzerRepository 'ps-parts' 'Write-Output "a";'
        # The files are dealt out by their size, which goes against the order of the names here
        foreach ($number in 1..9)
        {
            Set-RepositoryFile $repository "b$number.ps1" "Write-Output 'a';$("`n# text" * $number)"
        }
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        $names = @(
            $run.Line | Where-Object { $_ -match '\[PSAvoidSemicolonsAsLineTerminators\]' } |
                ForEach-Object { ($_ -split ':')[0] }
        )
        $names |
            Should-BeCollection @(
                'a.ps1', 'b1.ps1', 'b2.ps1', 'b3.ps1', 'b4.ps1', 'b5.ps1', 'b6.ps1', 'b7.ps1', 'b8.ps1', 'b9.ps1'
            )
    }

    It 'passes a repository without a PowerShell file and says so' {
        $repository = New-Repository 'ps-none'
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 0 -Because ($run.Line -join "`n")
        $run.Line | Should-BeCollection @('PowerShell check passed: no PowerShell files.')
    }

    It 'fails for a path that does not exist' {
        $run = Invoke-Check (Join-Path $TestDrive 'missing')
        $run.ExitCode | Should-Be 2 -Because ($run.Line -join "`n")
    }

    It 'checks the repository that holds it without -Path' {
        $repository = New-AnalyzerRepository 'ps-default' 'Write-Output "a";'
        $copy = Copy-Check $repository
        $run = Invoke-ChildScript $copy
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        ($run.Line -join "`n") | Should-MatchString 'a\.ps1:1: '
    }
}
