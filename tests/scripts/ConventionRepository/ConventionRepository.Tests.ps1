#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'ConventionRepository'
}

Describe 'Stop-ConventionRun' {
    It 'throws an error record with the usage id and the message' {
        $caught = $null
        try { Stop-ConventionRun -Message 'a usage error' } catch { $caught = $_ }
        $caught.FullyQualifiedErrorId | Should-BeString 'ConventionUsage'
        $caught.Exception.Message | Should-BeString 'a usage error'
    }
}

Describe 'Invoke-ConventionGit' {
    It 'returns the exit code and the output of git' {
        $repository = New-Repository 'git'
        $result = Invoke-ConventionGit -Root $repository -ArgumentList @('rev-parse', '--show-toplevel')
        $result.ExitCode | Should-Be 0
        # Git names the real path, which on macOS differs from the temporary folder behind its link (/var to /private/var), so the test compares the folder and not its spelling
        $top = $result.Output.Trim()
        Split-Path -Leaf $top | Should-BeString (Split-Path -Leaf $repository)
        Test-Path -LiteralPath (Join-Path $top 'keep.txt') | Should-BeTrue
    }

    It 'returns a nonzero exit code and the error of a failing command' {
        $repository = New-Repository 'failing'
        $result = Invoke-ConventionGit -Root $repository -ArgumentList @('rev-parse', '--verify', 'no-such-ref')
        $result.ExitCode | Should-NotBe 0
        $result.Error | Should-NotBeEmptyString
    }

    It 'prints a path with a non-ASCII letter unquoted' {
        $name = "$([char]0xE4).txt"
        $repository = New-Repository 'quote' @{ $name = 'x' }
        $result = Invoke-ConventionGit -Root $repository -ArgumentList @('ls-files')
        $result.Output | Should-MatchString ([regex]::Escape($name))
    }

    It 'ends the run when git cannot be started' {
        $repository = New-Repository 'nopath'
        $path = $env:PATH
        $env:PATH = ''
        try
        {
            $caught = $null
            try { Invoke-ConventionGit -Root $repository -ArgumentList @('status') } catch { $caught = $_ }
        }
        finally
        {
            $env:PATH = $path
        }
        $caught.FullyQualifiedErrorId | Should-BeString 'ConventionUsage'
        $caught.Exception.Message | Should-MatchString '^git could not be started'
        $caught.Exception.InnerException | Should-NotBeNull
    }
}

Describe 'Read-ConventionLine' {
    It 'reads the lines of the working tree without the final empty one' {
        $repository = New-Repository 'lines' @{ 'a.cs' = @('one', 'two') }
        $lines = (Read-ConventionLine -Root $repository -RelativePath 'a.cs').Line
        $lines | Should-BeCollection @('one', 'two')
    }

    It 'reads <Count> lines of a file that holds them' -ForEach @(
        @{ Content = ''; Count = 0 }
        @{ Content = "one`n"; Count = 1 }
        @{ Content = "one`ntwo`n"; Count = 2 }
    ) {
        $repository = New-Repository 'counted'
        [System.IO.File]::WriteAllText((Join-Path $repository 'a.cs'), $Content)

        $read = Read-ConventionLine -Root $repository -RelativePath 'a.cs'

        $read | Should-NotBeNull -ErrorAction Stop
        $read.Line.Count | Should-Be $Count
    }

    It 'reads the index content with -Staged' {
        $repository = New-Repository 'staged' @{ 'a.cs' = @('one') }
        Set-RepositoryFile $repository 'a.cs' @('changed')
        $staged = (Read-ConventionLine -Root $repository -RelativePath 'a.cs' -Staged).Line
        $staged | Should-BeCollection @('one')
        $worktree = (Read-ConventionLine -Root $repository -RelativePath 'a.cs').Line
        $worktree | Should-BeCollection @('changed')
    }

    It 'returns null for a missing file, also staged' {
        $repository = New-Repository 'missing'
        Read-ConventionLine -Root $repository -RelativePath 'none.cs' | Should-BeNull
        Read-ConventionLine -Root $repository -RelativePath 'none.cs' -Staged | Should-BeNull
    }

    It 'returns null for a build output, a lock and a binary path' -ForEach @(
        @{ Path = 'obj/a.g.cs' }, @{ Path = 'obj/a.cs' }, @{ Path = 'package-lock.json' }, @{ Path = 'logo.png' }
    ) {
        $repository = New-Repository 'skipped' @{ $Path = 'x' }
        Read-ConventionLine -Root $repository -RelativePath $Path | Should-BeNull
    }

    It 'returns null for a file with a NUL character' {
        $repository = New-Repository 'binary'
        [System.IO.File]::WriteAllText((Join-Path $repository 'a.cs'), "a`0b")
        Read-ConventionLine -Root $repository -RelativePath 'a.cs' | Should-BeNull
    }

    It 'returns null for a file above the size limit' {
        $repository = New-Repository 'large'
        [System.IO.File]::WriteAllText((Join-Path $repository 'a.cs'), [string]::new('a', 5MB + 1))
        Read-ConventionLine -Root $repository -RelativePath 'a.cs' | Should-BeNull
    }
}

Describe 'Get-RepositoryPath' {
    It 'holds the tracked and the untracked files and their folders, and no ignored file' {
        $repository = New-Repository 'paths' @{ '.gitignore' = @('out/'); 'a/b/c.txt' = @('x') }
        Set-RepositoryFile $repository 'a/new.txt' 'x'
        Set-RepositoryFile $repository 'out/d.txt' 'x'
        $paths = @(Get-RepositoryPath -Root $repository)
        foreach ($path in 'a', 'a/b', 'a/b/c.txt', 'a/new.txt')
        {
            $paths | Should-ContainCollection $path
        }
        $paths | Should-NotContainCollection 'out/d.txt'
    }
}
