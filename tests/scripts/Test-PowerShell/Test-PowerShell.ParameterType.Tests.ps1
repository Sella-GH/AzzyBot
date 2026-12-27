#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'PowerShellCheckTestHelpers.ps1')
}

Describe 'Test-PowerShell.ps1' {
    It 'fails a name that two files type differently, and counts no file that does not parse' {
        $repository = New-AnalyzerRepository 'ps-name' "$($script:Head)`nfunction Get-A`n{`n    [CmdletBinding()]`n    param([string]`$Letter)`n`n    Write-Output `$Letter`n}"
        Set-RepositoryFile $repository 'b.ps1' "$($script:Head)`nfunction Get-B`n{`n    [CmdletBinding()]`n    param([int]`$Letter)`n`n    Write-Output `$Letter`n}"
        Set-RepositoryFile $repository 'c.ps1' "function Get-C([bool]`$Letter)`n{`n    1 +`n}"
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        $found = @($run.Line -match '\[UseOneParameterType\]')
        $found | Should-BeCollection -Count 2 -ErrorAction Stop
        $found[0] | Should-BeLikeString 'a.ps1:12: `[UseOneParameterType`] -Letter *`[string`] in a.ps1:12*'
        $found[1] | Should-BeLikeString 'b.ps1:12: *`[int`] in b.ps1:12*'
    }

    It 'passes a name with two types where one place suppresses the rule' {
        $repository = New-AnalyzerRepository 'ps-name-suppressed' "$($script:Head)`nfunction Get-A`n{`n    [CmdletBinding()]`n    param([string]`$Letter)`n`n    Write-Output `$Letter`n}"
        Set-RepositoryFile $repository 'b.ps1' "$($script:Head)`nfunction Get-B`n{`n    [CmdletBinding()]`n    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('UseOneParameterType', 'Letter', Justification = 'a sample')]`n    param([int]`$Letter)`n`n    Write-Output `$Letter`n}"
        $run = Invoke-Check $repository
        $run.ExitCode | Should-Be 0 -Because ($run.Line -join "`n")
    }

    It 'finds a name that a changed and an unchanged file type differently' {
        $repository = New-CheckedRepository 'ps-name-changed' @{ 'b.ps1' = "$($script:Head)`nfunction Get-B`n{`n    [CmdletBinding()]`n    param([string]`$Letter)`n`n    Write-Output `$Letter`n}" }
        Set-RepositoryFile $repository 'c.ps1' "$($script:Head)`nfunction Get-C`n{`n    [CmdletBinding()]`n    param([int]`$Letter)`n`n    Write-Output `$Letter`n}"
        $run = Invoke-HeldCheck $repository
        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        $run.Line[0] | Should-BeString 'Only the files that differ from main are analysed.' -CaseSensitive
        @($run.Line -cmatch '^[bc]\.ps1:12: \[UseOneParameterType\] ') | Should-BeCollection -Count 2
        $run.Line[-1] | Should-MatchString ' 1 of \d+ files analysed\.\z'
    }
}
