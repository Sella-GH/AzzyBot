#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'GitStatus'
}

Describe 'Get-GitStatusEntry' {
    It 'returns nothing for a clean tree' {
        $repository = New-Repository 'clean'
        @(Get-GitStatusEntry -WorkingDirectory $repository).Count | Should-Be 0
    }

    It 'lists every untracked file of a new directory' {
        $repository = New-Repository 'untracked'
        Set-RepositoryFile $repository 'dir/one.txt' 'a'
        Set-RepositoryFile $repository 'dir/two.txt' 'b'
        $entries = @(Get-GitStatusEntry -WorkingDirectory $repository)
        $entries.Count | Should-Be 2
        $entries.Status | Select-Object -Unique | Should-BeString '??'
        $entries.Path | Should-BeCollection @('dir/one.txt', 'dir/two.txt')
    }

    It 'reports a modified and a staged file with their codes' {
        $repository = New-Repository 'changed' @{ 'a.txt' = 'x'; 'b.txt' = 'y' }
        Set-RepositoryFile $repository 'a.txt' 'changed'
        Set-RepositoryFile $repository 'b.txt' 'changed'
        git -C $repository add b.txt
        $entries = @(Get-GitStatusEntry -WorkingDirectory $repository)
        ($entries | Where-Object Path -EQ 'a.txt').Status | Should-BeString ' M'
        ($entries | Where-Object Path -EQ 'b.txt').Status | Should-BeString 'M '
    }

    It 'gives the new path of a rename and skips the old one' {
        $repository = New-Repository 'renamed' @{ 'old.txt' = 'some content that is long enough to be recognised' }
        git -C $repository mv old.txt new.txt
        $entries = @(Get-GitStatusEntry -WorkingDirectory $repository)
        $entries.Count | Should-Be 1
        $entries[0].Status | Should-BeString 'R '
        $entries[0].Path | Should-BeString 'new.txt'
    }

    It 'lists a changed submodule that .gitmodules ignores' {
        $repository = New-Repository 'submodule'
        Add-IgnoredSubmodule $repository
        Set-RepositoryFile $repository 'sub/inner.txt' 'changed'
        @(Get-GitStatusEntry -WorkingDirectory $repository).Path | Should-BeCollection @('sub')
    }

    It 'returns a path with a space and a non-ASCII letter unquoted' {
        $repository = New-Repository 'names'
        $name = "a b $([char]0xE4).txt"
        Set-RepositoryFile $repository $name 'x'
        @(Get-GitStatusEntry -WorkingDirectory $repository).Path | Should-BeCollection @($name)
    }

    It 'throws outside a repository' {
        $directory = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'plain')).FullName
        $env:GIT_CEILING_DIRECTORIES = $TestDrive
        try
        {
            { Get-GitStatusEntry -WorkingDirectory $directory } |
                Should-Throw -ExceptionType ([System.InvalidOperationException]) -ExceptionMessage '*git status failed*'
        }
        finally
        {
            Remove-Item Env:GIT_CEILING_DIRECTORIES
        }
    }
}
