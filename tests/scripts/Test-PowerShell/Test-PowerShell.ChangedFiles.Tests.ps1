#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'PowerShellCheckTestHelpers.ps1')
}

Describe 'Test-PowerShell.ps1' {
    Context 'a branch with changes of every kind' {
        BeforeAll {
            $finding = 'Write-Output "a";'
            $files = @{}
            foreach ($name in 'unchanged', 'ahead', 'committed', 'staged', 'unstaged', 'old', 'gone')
            {
                # test-graph: allow-data - The names are files of a repository of the test.
                $files["$name.ps1"] = $finding
            }
            $repository = New-CheckedRepository 'ps-changed' $files
            # A commit of the base after the branch left it is no change of the branch
            git -C $repository checkout --quiet main
            Add-Content -LiteralPath (Join-Path $repository 'ahead.ps1') -Value '# main'
            git -C $repository commit --quiet --all --message ahead
            git -C $repository checkout --quiet change
            Add-Content -LiteralPath (Join-Path $repository 'committed.ps1') -Value '# committed'
            git -C $repository commit --quiet --all --message committed
            git -C $repository mv old.ps1 renamed.ps1
            git -C $repository rm --quiet gone.ps1
            Add-Content -LiteralPath (Join-Path $repository 'staged.ps1') -Value '# staged'
            git -C $repository add staged.ps1
            Add-Content -LiteralPath (Join-Path $repository 'unstaged.ps1') -Value '# unstaged'
            Set-RepositoryFile $repository 'untracked.ps1' $finding
            $script:Run = Invoke-HeldCheck $repository
        }

        It 'analyses the committed, staged, unstaged, untracked and renamed files' {
            $script:Run.ExitCode | Should-Be 1 -Because ($script:Run.Line -join "`n")
            $names = @(
                $script:Run.Line -cmatch ':1: \[PSAvoidSemicolonsAsLineTerminators\]' |
                    ForEach-Object { ($_ -split ':')[0] }
            )
            $names | Should-BeCollection @('committed.ps1', 'renamed.ps1', 'staged.ps1', 'unstaged.ps1', 'untracked.ps1')
        }

        It 'says in its first line that it analyses the changed files, and in its last how many of how many' {
            $script:Run.Line[0] | Should-BeString 'Only the files that differ from main are analysed.' -CaseSensitive
            $script:Run.Line[-1] | Should-MatchString ' 5 of \d\d files analysed\.\z'
        }
    }

    It 'formats with -Fix only the files that differ from the commit of -Base' {
        $unformatted = "$($script:Head)`nfunction Write-A {`n    Write-Output 1`n}"
        $repository = New-CheckedRepository 'ps-fix' @{ 'earlier.ps1' = $unformatted; 'later.ps1' = $unformatted }
        Add-Content -LiteralPath (Join-Path $repository 'earlier.ps1') -Value '# earlier'
        git -C $repository commit --quiet --all --message earlier
        git -C $repository branch lower
        Add-Content -LiteralPath (Join-Path $repository 'later.ps1') -Value '# later'
        $before = Get-Content -Raw -LiteralPath (Join-Path $repository 'earlier.ps1')

        $run = Invoke-HeldCheck $repository @('-Fix', '-Base', 'lower')

        @($run.Line -cmatch ': reformatted\z') |
            Should-BeCollection @('later.ps1: reformatted') -Because ($run.Line -join "`n")
        @($run.Line -cmatch '^earlier\.ps1') | Should-BeCollection -Count 0
        Get-Content -Raw -LiteralPath (Join-Path $repository 'earlier.ps1') | Should-BeString $before -CaseSensitive
    }

    It 'analyses none and still compares the types when the change holds no PowerShell file' {
        $typed = "$($script:Head)`nfunction Get-{0}`n{{`n    [CmdletBinding()]`n    param([{1}]`$Letter)`n`n    Write-Output `$Letter;`n}}"
        $repository = New-CheckedRepository 'ps-no-script' @{
            'b.ps1' = ($typed -f 'B', 'string')
            'c.ps1' = ($typed -f 'C', 'int')
        }
        Set-RepositoryFile $repository 'keep.txt' 'two'

        $run = Invoke-HeldCheck $repository

        $run.ExitCode | Should-Be 1 -Because ($run.Line -join "`n")
        @($run.Line -cmatch '^[bc]\.ps1:12: \[UseOneParameterType\] ') | Should-BeCollection -Count 2
        @($run.Line -cmatch 'PSAvoidSemicolons') | Should-BeCollection -Count 0
        $run.Line[-1] | Should-MatchString ' 0 of \d\d files analysed\.\z'
    }
}
