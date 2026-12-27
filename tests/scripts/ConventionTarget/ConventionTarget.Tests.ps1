#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'ConventionRepository', 'ConventionTarget'
}

Describe 'ConvertFrom-ConventionDiff' {
    It 'maps the added lines of every file' {
        $diff = "diff --git a/a.cs b/a.cs`n--- a/a.cs`n+++ b/a.cs`n@@ -1,0 +2,2 @@`n+one`n+two`n@@ -9 +11 @@`n-old`n+new`ndiff --git a/b.cs b/b.cs`n--- /dev/null`n+++ b/b.cs`n@@ -0,0 +1 @@`n+x"
        $map = ConvertFrom-ConventionDiff -Diff $diff
        @($map['a.cs'] | Sort-Object) | Should-BeCollection @(2, 3, 11)
        @($map['b.cs']) | Should-BeCollection @(1)
    }

    It 'keeps paths apart that differ only in capital letters' {
        $diff = "diff --git a/a.md b/a.md`n+++ b/a.md`n@@ -0,0 +1 @@`n+x`ndiff --git a/A.md b/A.md`n+++ b/A.md`n@@ -0,0 +2 @@`n+y"
        $map = ConvertFrom-ConventionDiff -Diff $diff
        $map.Count | Should-Be 2
        @($map['a.md']) | Should-BeCollection @(1)
        @($map['A.md']) | Should-BeCollection @(2)
    }

    It 'maps nothing for an empty diff' {
        (ConvertFrom-ConventionDiff -Diff '').Count | Should-Be 0
    }
}

Describe 'Resolve-ConventionRoot' {
    It 'returns the top-level directory of the checkout that holds the path' {
        $repository = New-Repository 'root' @{ 'sub/a.cs' = @('x') }
        $root = Resolve-ConventionRoot -Path (Join-Path $repository 'sub')
        # Git names the real path, which on macOS differs from the temporary folder behind its link (/var to /private/var), so the test compares the folder and not its spelling
        Split-Path -Leaf $root | Should-BeString (Split-Path -Leaf $repository)
        Test-Path -LiteralPath (Join-Path $root 'keep.txt') | Should-BeTrue
    }

    It 'refuses a path that is no repository' {
        { Resolve-ConventionRoot -Path $TestDrive } | Should-Throw -ExceptionMessage '*not inside a git repository*'
    }

    It 'refuses a path that is no directory' {
        { Resolve-ConventionRoot -Path (Join-Path $TestDrive 'missing') } | Should-Throw -ExceptionMessage '*is not a directory*'
    }
}

Describe 'Get-ConventionTarget' {
    It 'selects the changed lines of a file that the branch changed, and every line with -All' {
        $repository = New-Repository 'changed' @{ 'a.cs' = @('one', 'two') }
        Add-Content (Join-Path $repository 'a.cs') 'three'
        $target = @(Get-ConventionTarget -Root $repository -Base main)
        $target.Path | Should-BeCollection @('a.cs')
        @($target[0].Changed) | Should-BeCollection @(3)
        $all = @(Get-ConventionTarget -Root $repository -Base main -All)
        $all.Path | Should-ContainCollection 'a.cs'
        @($all | Where-Object { $null -ne $_.Changed }).Count | Should-Be 0
    }

    It 'counts an untracked file whole' {
        $repository = New-Repository 'untracked'
        Set-RepositoryFile $repository 'new.cs' @('x')
        $target = @(Get-ConventionTarget -Root $repository -Base main)
        $target.Path | Should-BeCollection @('new.cs')
        $target[0].Changed | Should-BeNull
    }

    It 'lists a renamed file as added whole with -NoRenames only' {
        $repository = New-Repository 'renamed' @{ 'a.cs' = @('x') }
        git -C $repository mv a.cs b.cs
        @(Get-ConventionTarget -Root $repository -Base main).Count | Should-Be 0
        $target = @(Get-ConventionTarget -Root $repository -Base main -NoRenames)
        $target.Path | Should-BeCollection @('b.cs')
        @($target[0].Changed) | Should-BeCollection @(1)
    }

    It 'selects the staged lines from the index with -Staged' {
        $repository = New-Repository 'staged'
        Set-RepositoryFile $repository 'a.cs' @('x')
        git -C $repository add a.cs
        Set-RepositoryFile $repository 'a.cs' @('x', 'y')
        $target = @(Get-ConventionTarget -Root $repository -Base main -Staged)
        $target.Path | Should-BeCollection @('a.cs')
        @($target[0].Changed) | Should-BeCollection @(1)
    }

    It 'limits the files with -File, also as a comma separated list' {
        $repository = New-Repository 'filter' @{ 'a.cs' = @('x'); 'b.cs' = @('x') }
        Add-Content (Join-Path $repository 'a.cs') 'y'
        Add-Content (Join-Path $repository 'b.cs') 'y'
        (@(Get-ConventionTarget -Root $repository -Base main -File 'b.cs')).Path | Should-BeCollection @('b.cs')
        (@(Get-ConventionTarget -Root $repository -Base main -File 'a.cs,b.cs')).Path | Should-BeCollection @('a.cs', 'b.cs')
    }

    It 'refuses -Staged together with -All' {
        $repository = New-Repository 'conflict'
        { Get-ConventionTarget -Root $repository -Base main -Staged -All } | Should-Throw -ExceptionMessage '*cannot be combined*'
    }

    It 'refuses a base that does not exist' {
        $repository = New-Repository 'no-base'
        { Get-ConventionTarget -Root $repository -Base nowhere } | Should-Throw -ExceptionMessage '*not found*'
    }

    It 'takes the dot of the root for itself, in any letter case' {
        $root = Join-Path $TestDrive 'repo.v1'
        Set-RepositoryFile $root 'a.cs' 'x'
        { Get-ConventionTarget -Root $root -Base main -All -File (Join-Path $TestDrive 'repoXv1/a.cs') } |
            Should-Throw -ExceptionMessage '*is outside the repository*'
        (Get-ConventionTarget -Root $root -Base main -All -File (Join-Path $TestDrive 'REPO.V1/a.cs')).Path |
            Should-BeString 'a.cs'
    }

    It 'refuses a file outside the repository' {
        $repository = New-Repository 'outside'
        { Get-ConventionTarget -Root $repository -Base main -File (Join-Path $TestDrive 'other.cs') } |
            Should-Throw -ExceptionMessage '*is outside the repository*'
    }
}
