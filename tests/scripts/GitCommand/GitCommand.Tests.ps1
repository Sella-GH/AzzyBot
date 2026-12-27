#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'GitCommand'
}

Describe 'Invoke-Git' {
    BeforeAll {
        $script:Repository = New-Repository 'git-command' @{ 'sub/ä.txt' = @('x') }
    }

    It 'returns the output lines of a command that succeeds' {
        Invoke-Git -Path $script:Repository -ArgumentList @('rev-parse', '--abbrev-ref', 'HEAD') | Should-BeString 'main'
    }

    It 'leaves the standard error out of the lines of a command that succeeds' {
        @(Invoke-Git -Path $script:Repository -ArgumentList @('switch', '--quiet', '--create', 'side')).Count |
            Should-Be 0
        @(Invoke-Git -Path $script:Repository -ArgumentList @('switch', 'main')).Count | Should-Be 0
    }

    It 'throws with the exit code and the output when a command fails' {
        { Invoke-Git -Path $script:Repository -ArgumentList @('rev-parse', '--verify', 'no-such-ref') } |
            Should-Throw -ExceptionMessage '*git rev-parse --verify no-such-ref failed (exit code 128)*'
    }

    It 'returns $null for a failed command with -OnFailure Null' {
        Invoke-Git -Path $script:Repository -ArgumentList @('rev-parse', '--verify', 'no-such-ref') -OnFailure Null |
            Should-BeNull
    }

    It 'returns the result with the exit code for a failed command with -OnFailure Result' {
        $list = @('rev-parse', '--verify', 'no-such-ref')
        $result = Invoke-Git -Path $script:Repository -ArgumentList $list -OnFailure Result
        $result.ExitCode | Should-Be 128
        $result.Error | Should-NotBeEmptyString
    }

    It 'quotes a non-ASCII path unless -UnquotedPaths is set' {
        (Invoke-Git -Path $script:Repository -ArgumentList @('ls-files') | Where-Object { $_ -like 'sub/*' }) |
            Should-NotBe 'sub/ä.txt'
        (Invoke-Git -Path $script:Repository -ArgumentList @('ls-files') -UnquotedPaths |
            Where-Object { $_ -like 'sub/*' }) | Should-BeString 'sub/ä.txt'
    }

    It 'throws when git cannot be started in the folder' {
        { Invoke-Git -Path (Join-Path $TestDrive 'missing-folder') -ArgumentList @('status') -OnFailure Null } |
            Should-Throw -ExceptionMessage '*missing-folder*' -FullyQualifiedErrorId 'Win32Exception,*'
    }
}
