#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'PowerShellCheckTestHelpers.ps1')

    # A repository whose a.ps1 needs the formatter and whose b.ps1 stops every run
    function script:New-CrashingRepository
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Name)

        $repository = New-AnalyzerRepository $Name "$($script:Head)`nfunction Get-A {`n    1`n}"
        # b.ps1 stays in the index as a file but is a directory on disk, so every run fails on it after a.ps1, as a run does when the analyser crashes
        Set-RepositoryFile $repository 'b.ps1' "Write-Output 'b'"
        git -C $repository add --all
        git -C $repository commit --quiet --message two
        Remove-Item (Join-Path $repository 'b.ps1')
        $null = New-Item -ItemType Directory -Path (Join-Path $repository 'b.ps1')

        return $repository
    }
}

Describe 'Test-PowerShell.ps1' {
    It 'ends with exit code 2 when a rule of our own throws, and names the rule' {
        $repository = New-AnalyzerRepository 'ps-throw' "$($script:Head)`nWrite-Output 'a'"
        $copy = Copy-Check $repository
        # The check reads the rules beside itself, so a rule that throws stands in the copy
        Set-RepositoryFile $repository 'scripts/PowerShellRuleText.psm1' @(
            'function Find-AvoidLineContinuationFinding { param($Context) throw ''boom'' }'
            'function Find-AvoidTypographicQuoteFinding { param($Context) }'
            'function Find-UseStrictPatternFinding { param($Context) }'
            'Export-ModuleMember -Function Find-AvoidLineContinuationFinding, Find-AvoidTypographicQuoteFinding, Find-UseStrictPatternFinding'
        )
        $run = Invoke-ChildScript $copy
        $run.ExitCode | Should-Be 2 -Because ($run.Line -join "`n")
        ($run.Line -join "`n") | Should-MatchString 'Rule AvoidLineContinuation failed on .*: boom'
    }

    It 'ends with exit code 2 when our own rules cannot be loaded, where the analyser would only warn' {
        $repository = New-AnalyzerRepository 'ps-load' "$($script:Head)`nWrite-Output 'a'"
        $copy = Copy-Check $repository
        Remove-Item -LiteralPath (Join-Path $repository 'scripts/PowerShellRuleText.psm1')
        $run = Invoke-ChildScript $copy
        $run.ExitCode | Should-Be 2 -Because ($run.Line -join "`n")
        ($run.Line -join "`n") | Should-MatchString 'PowerShellRuleText\.psm1'
    }

    It 'ends with exit code 2 in a folder with brackets, where the analyser would pass over our own rules' {
        $repository = New-AnalyzerRepository 'ps-folder' "$($script:Head)`nNew-Item -Path 'b' | Out-Null"
        $null = Copy-Check $repository
        $moved = "$repository [b]"
        [System.IO.Directory]::Move($repository, $moved)
        $run = Invoke-ChildScript (Join-Path $moved 'scripts/Test-PowerShell.ps1')
        $run.ExitCode | Should-Be 2 -Because ($run.Line -join "`n")
        ($run.Line -join "`n") | Should-MatchString 'cannot run from .*brackets'
    }

    It 'rewrites no file with -Fix when the run fails after it has checked the file' {
        $repository = New-CrashingRepository 'ps-crash'
        $before = Get-Content -Raw (Join-Path $repository 'a.ps1')
        $run = Invoke-Check $repository @('-Fix')
        $run.ExitCode | Should-Be 2 -Because ($run.Line -join "`n")
        ($run.Line -join "`n") | Should-MatchString 'PSScriptAnalyzer failed in five runs'
        Get-Content -Raw (Join-Path $repository 'a.ps1') | Should-BeString $before -CaseSensitive
    }

    It 'repeats a failed run also where the environment already limits .NET to one processor' {
        $before = $env:DOTNET_PROCESSOR_COUNT
        $env:DOTNET_PROCESSOR_COUNT = '1'
        try
        {
            $run = Invoke-Check (New-CrashingRepository 'ps-one-processor')
        }
        finally
        {
            $env:DOTNET_PROCESSOR_COUNT = $before
        }
        ($run.Line -join "`n") | Should-MatchString 'PSScriptAnalyzer failed in five runs'
    }
}
