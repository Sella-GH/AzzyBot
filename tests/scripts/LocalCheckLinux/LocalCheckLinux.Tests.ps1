#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckLinux', 'LocalCheckTools'

    $script:Image = (Get-ToolPin -Name 'script-test-image').image

    # The context of a run whose Pester steps covered the folders
    function script:New-LinuxContext
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Root = $script:Repository, [string[]]$Folders = @('tests/scripts/A', 'tests/scripts/B'))

        return [pscustomobject]@{ Root = $Root; Pester = [pscustomobject]@{ Linux = $Folders } }
    }

    function script:New-Answer
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([int]$ExitCode = 0, [string]$Output = '', [string]$Problem = '', [switch]$TimedOut)

        return [pscustomobject]@{ ExitCode = $ExitCode; Output = $Output; Error = $Problem; TimedOut = [bool]$TimedOut }
    }
}

Describe 'Invoke-LocalCheckLinuxStep' {
    BeforeAll {
        # A path with a space, as a folder of a user can have one
        $script:Repository = New-Repository 'linux work'
    }

    BeforeEach {
        $script:Run = @()
        Mock -ModuleName LocalCheckLinux Test-LinuxHost { $false }
        Mock -ModuleName LocalCheckDocker Get-Command { [pscustomobject]@{ Source = 'the-docker' } } -ParameterFilter {
            $Name -eq 'docker'
        }
        Mock -ModuleName LocalCheckContainer Invoke-Process { New-Answer }
        Mock -ModuleName LocalCheckDocker Invoke-Process { New-Answer -Output "linux 16`n" } -ParameterFilter {
            $ArgumentList[0] -eq 'info'
        }
        Mock -ModuleName LocalCheckContainer Invoke-Logged { $script:Run = $Arguments; 0 }
    }

    It 'passes without a folder and asks Docker nothing' {
        $result = Invoke-LocalCheckLinuxStep (New-LinuxContext -Folders @()) (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString 'no test'
        Should-NotInvoke Invoke-Process -ModuleName LocalCheckContainer
        Should-NotInvoke Invoke-Process -ModuleName LocalCheckDocker
        Should-NotInvoke Invoke-Logged -ModuleName LocalCheckContainer
    }

    It 'passes on Linux, where the tests of the run ran already' {
        Mock -ModuleName LocalCheckLinux Test-LinuxHost { $true }
        $result = Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString 'the tests of this run ran on Linux already'
        Should-NotInvoke Invoke-Process -ModuleName LocalCheckContainer
        Should-NotInvoke Invoke-Process -ModuleName LocalCheckDocker
        Should-NotInvoke Invoke-Logged -ModuleName LocalCheckContainer
    }

    It 'throws for a skip without docker on PATH' {
        Mock -ModuleName LocalCheckDocker Get-Command { } -ParameterFilter { $Name -eq 'docker' }
        { Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile) } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage 'docker is not on PATH'
    }

    It 'throws for a skip when <Case>' -ForEach @(
        @{ Case = 'the daemon does not answer'; Code = 1; Output = " 0`n"; Problem = "cannot connect`nmore"; Message = 'the Docker daemon does not answer: cannot connect' }
        @{
            Case = 'an old docker reports no daemon with the exit code 0'
            Code = 0
            Output = " 0`n"
            Problem = ''
            Message = 'the Docker daemon does not answer: '
        }
        @{ Case = 'Docker runs Windows containers'; Code = 0; Output = "windows 8`n"; Problem = ''; Message = 'Docker runs Windows containers*' }
    ) {
        $script:Info = New-Answer $Code $Output $Problem
        Mock -ModuleName LocalCheckDocker Invoke-Process { $script:Info } -ParameterFilter { $ArgumentList[0] -eq 'info' }
        { Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile) } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage $Message
        Should-NotInvoke Invoke-Logged -ModuleName LocalCheckContainer
    }

    It 'throws for a skip when the daemon hangs' {
        Mock -ModuleName LocalCheckDocker Invoke-Process { New-Answer -ExitCode -1 -TimedOut } -ParameterFilter {
            $ArgumentList[0] -eq 'info' -and $TimeoutSeconds -eq 60
        }
        { Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile) } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage 'the Docker daemon does not answer within 60 seconds'
        Should-NotInvoke Invoke-Logged -ModuleName LocalCheckContainer
    }

    It 'runs the script in a container of the pinned image, which sees the Git directory alone and leaves nothing behind' {
        $result = Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile)

        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeLikeString 'in the image *'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckContainer -Times 1 -Exactly
        $git = git -C $Repository rev-parse --path-format=absolute --git-common-dir
        $Run[0..3] | Should-BeCollection @('run', '--rm', '--init', '--name')
        $Run[4] | Should-MatchString '^local-check-script-test-[0-9a-f]{32}$'
        $Run[5..12] |
            Should-BeCollection @(
                '--cpus', '8', '--mount', "type=bind,source=$git,target=/source,readonly", '--mount',
                'type=volume,source=local-check-script-test-modules,target=/root/.local/share/powershell/Modules', '--mount',
                'type=volume,source=local-check-script-test-tools,target=/root/.cache/local-check/tools'
            )
        $Run[13..15] | Should-BeCollection @($Image, 'bash', '-c')
        $Run[16] | Should-BeLikeString '*git clone -q --shared --no-checkout /source /work && *git checkout -q -B script-test "$1" && exec pwsh *scripts/Invoke-ScriptTest.ps1 -Folders "$3" -ThrottleLimit "$2" -OldestPowerShell'
        $Run[16] | Should-NotMatchString '[\r\n]'
        $Run[17..20] |
            Should-BeCollection @('bash', (git -C $Repository rev-parse HEAD), '8', 'tests/scripts/A,tests/scripts/B')
        $name = $Run[4]
        Should-Invoke Invoke-Process -ModuleName LocalCheckContainer -Times 1 -Exactly -ParameterFilter {
            $ArgumentList[0] -eq 'rm' -and $ArgumentList[1] -eq '--force' -and $ArgumentList[2] -ceq $name
        }
    }

    It 'gives the container no more processors than the daemon has' {
        Mock -ModuleName LocalCheckDocker Invoke-Process { New-Answer -Output "linux 2`n" } -ParameterFilter {
            $ArgumentList[0] -eq 'info'
        }
        $null = Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile)
        $Run[6] | Should-BeString '2'
        $Run[-2] | Should-BeString '2'
    }

    It 'mounts the shared Git directory of a worktree, and quotes a path with a comma' {
        $repository = New-Repository 'a,b'
        $worktree = "$repository-worktree"
        git -C $repository worktree add --quiet --detach $worktree 2> $null
        $null = Invoke-LocalCheckLinuxStep (New-LinuxContext -Root $worktree) (New-LogFile)
        $git = git -C $repository rev-parse --path-format=absolute --git-common-dir
        $Run[8] | Should-BeString "type=bind,`"source=$git`",target=/source,readonly"
    }

    It 'removes the container also when the run stops' {
        Mock -ModuleName LocalCheckContainer Invoke-Logged { throw 'stopped' }
        { Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile) } | Should-Throw -ExceptionMessage 'stopped'
        Should-Invoke Invoke-Process -ModuleName LocalCheckContainer -Times 1 -Exactly -ParameterFilter {
            $ArgumentList[0] -eq 'rm'
        }
    }

    It 'pulls the image only when it is missing' {
        $null = Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile)
        Should-NotInvoke Invoke-Logged -ModuleName LocalCheckContainer -ParameterFilter { $Arguments[0] -eq 'pull' }
        Mock -ModuleName LocalCheckContainer Invoke-Process { New-Answer 1 } -ParameterFilter { $ArgumentList[0] -eq 'image' }
        $null = Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile)
        Should-Invoke Invoke-Logged -ModuleName LocalCheckContainer -Times 1 -Exactly -ParameterFilter {
            $Arguments[0] -eq 'pull' -and $Arguments[-1] -ceq $script:Image
        }
    }

    It 'throws for a skip when the pull fails because of <Case>' -ForEach @(
        @{ Case = 'the name of the registry'; Line = 'Error response from daemon: failed to resolve reference "x": failed to do request: Head "https://x": dial tcp: lookup x: no such host' }
        @{ Case = 'a timeout'; Line = 'Error response from daemon: Get "https://x/v2/": net/http: TLS handshake timeout' }
    ) {
        $script:Line = $Line
        Mock -ModuleName LocalCheckContainer Invoke-Process { New-Answer 1 } -ParameterFilter { $ArgumentList[0] -eq 'image' }
        Mock -ModuleName LocalCheckContainer Invoke-Logged { Add-Content -LiteralPath $Log -Value $script:Line; 1 }
        { Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile) } |
            Should-Throw -ExceptionType ([System.Net.WebException]) -ExceptionMessage 'the pull of the image failed: *'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckContainer -Times 1 -Exactly
    }

    It 'fails when the registry does not have the image' {
        Mock -ModuleName LocalCheckContainer Invoke-Process { New-Answer 1 } -ParameterFilter { $ArgumentList[0] -eq 'image' }
        Mock -ModuleName LocalCheckContainer Invoke-Logged {
            Add-Content -LiteralPath $Log -Value 'Error response from daemon: failed to resolve reference "x": x: not found'
            1
        }
        $result = Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile)
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'docker pull ended with exit code 1'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckContainer -Times 1 -Exactly
    }

    It 'skips and names what the container could not download' {
        Mock -ModuleName LocalCheckContainer Invoke-Logged {
            Add-Content -LiteralPath $Log -Value 'Download failed: download of gitleaks 1.0.0 failed: offline'
            3
        }
        $result = Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile)
        $result.Status | Should-BeString 'SKIP'
        $result.Detail | Should-BeString 'in the container: Download failed: download of gitleaks 1.0.0 failed: offline'
    }

    It 'fails for the exit code <Code> of the container' -ForEach @(
        @{ Code = 1 }
        # The code of a failed download without its line
        @{ Code = 3 }
        @{ Code = 128 }
    ) {
        $script:Code = $Code
        Mock -ModuleName LocalCheckContainer Invoke-Logged { $script:Code }
        $result = Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile)
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString "exit code $Code in the container"
        $result.FailedFile | Should-BeNull
    }

    It 'names the failed test files <Case>' -ForEach @(
        @{ Case = 'of the log'; Total = '3 tests passed, 2 failed and 0 skipped. 1 of 3 test files passed.'; Expected = @('tests/scripts/A/a.Tests.ps1', 'tests/scripts/B/b.Tests.ps1') }
        @{ Case = 'only when the total counts as many'; Total = '3 tests passed, 3 failed and 0 skipped. 0 of 3 test files passed.'; Expected = @() }
    ) {
        $script:Line = @(
            '==> tests/scripts/A/a.Tests.ps1 failed: exit code 1'
            'a line of the test'
            '==> tests/scripts/B/b.Tests.ps1 failed: no test ran'
            $Total
            'Failed: a.fails - x'
        )
        Mock -ModuleName LocalCheckContainer Invoke-Logged { Add-Content -LiteralPath $Log -Value $script:Line; 1 }
        $result = Invoke-LocalCheckLinuxStep (New-LinuxContext) (New-LogFile)
        @($result.FailedFile | Where-Object { $_ }) | Should-BeCollection $Expected
    }
}
