#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'PowerShellCheckTestHelpers.ps1')

    # A branch with one change, and a finding in a file that it leaves alone
    function script:New-ChangedRepository
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Name)

        $repository = New-CheckedRepository $Name @{ 'unchanged.ps1' = 'Write-Output "a";' }
        Set-RepositoryFile $repository 'changed.ps1' "$($script:Head)`nWrite-Output 'a'"
        git -C $repository add --all
        git -C $repository commit --quiet --message changed

        return $repository
    }

    # Every file is analysed, so the finding of the file that no change touches is reported
    function script:Assert-WholeCheck
    {
        [CmdletBinding()]
        param([pscustomobject]$Run, [string]$Reason)

        $Run.Line[0] |
            Should-BeString "Every file is analysed, because $Reason." -CaseSensitive -Because ($Run.Line -join "`n")
        @($Run.Line -cmatch '^unchanged\.ps1:1: \[PSAvoidSemicolonsAsLineTerminators\]') | Should-BeCollection -Count 1
        $Run.Line[-1] | Should-MatchString ' (\d+) of \1 files analysed\.\z'
    }
}

Describe 'Test-PowerShell.ps1' {
    It 'analyses every file with -All' {
        Assert-WholeCheck (Invoke-HeldCheck (New-ChangedRepository 'ps-all') @('-All')) '-All is given'
    }

    It 'analyses every file where nothing differs from the base' {
        $repository = New-CheckedRepository 'ps-same' @{ 'unchanged.ps1' = 'Write-Output "a";' }
        Assert-WholeCheck (Invoke-HeldCheck $repository) 'nothing differs from main'
    }

    It 'analyses every file where no base is found' {
        $repository = New-ChangedRepository 'ps-no-base'
        git -C $repository branch --quiet --delete --force main
        Assert-WholeCheck (Invoke-HeldCheck $repository) 'main was not found'
    }

    It 'analyses every file where HEAD and the base have no merge base' {
        $repository = New-ChangedRepository 'ps-orphan'
        git -C $repository checkout --quiet --orphan alone
        git -C $repository commit --quiet --message alone
        Assert-WholeCheck (Invoke-HeldCheck $repository) 'git found no merge base of main and HEAD'
    }

    It 'analyses every file where git cannot compare with the merge base' {
        $repository = New-ChangedRepository 'ps-no-tree'
        # Without the tree of the base commit its name is still found, and its files are not
        $tree = git -C $repository rev-parse 'main^{tree}'
        $object = "$($tree.Substring(0, 2))/$($tree.Substring(2))"
        Remove-Item -LiteralPath (Join-Path $repository ".git/objects/$object") -Force
        Assert-WholeCheck (Invoke-HeldCheck $repository) 'git could not list what differs from main'
    }

    It 'analyses every file of a repository of -Path that does not hold the check' {
        $repository = New-AnalyzerRepository 'ps-other' "$($script:Head)`nWrite-Output 'a'"
        Set-RepositoryFile $repository 'unchanged.ps1' 'Write-Output "a";'
        git -C $repository add --all
        git -C $repository commit --quiet --message two
        git -C $repository checkout --quiet -b change
        Set-RepositoryFile $repository 'a.ps1' "$($script:Head)`nWrite-Output 'b'"
        Assert-WholeCheck (Invoke-Check $repository) '-Path names a repository that does not hold this check'
    }
}
