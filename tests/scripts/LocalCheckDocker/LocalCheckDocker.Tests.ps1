#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckDocker'

    function script:New-Answer
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([int]$ExitCode = 0, [string]$Output = '', [string]$Problem = '', [switch]$TimedOut)

        return [pscustomobject]@{ ExitCode = $ExitCode; Output = $Output; Error = $Problem; TimedOut = [bool]$TimedOut }
    }
}

Describe 'Get-LocalDocker' {
    BeforeEach {
        Mock -ModuleName LocalCheckDocker Get-Command { [pscustomobject]@{ Source = 'the-docker' } }
    }

    It 'returns the path of docker and the processors of its daemon' {
        Mock -ModuleName LocalCheckDocker Invoke-Process { New-Answer -Output "linux 16`n" }
        $docker = Get-LocalDocker
        $docker.FilePath | Should-BeString 'the-docker'
        $docker.ProcessorCount | Should-Be 16
    }

    It 'throws for a skip without docker on PATH' {
        Mock -ModuleName LocalCheckDocker Get-Command { }
        Mock -ModuleName LocalCheckDocker Invoke-Process { throw 'no program to start' }
        { Get-LocalDocker } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage 'docker is not on PATH'
    }

    It 'throws for a skip when <Case>' -ForEach @(
        @{
            Case = 'the daemon does not answer'
            Answer = @{ ExitCode = 1; Output = " 0`n"; Problem = "cannot connect`nmore" }
            Message = 'the Docker daemon does not answer: cannot connect'
        }
        @{
            Case = 'an old docker reports no daemon with the exit code 0'
            Answer = @{ Output = " 0`n" }
            Message = 'the Docker daemon does not answer: '
        }
        @{
            Case = 'Docker runs Windows containers'
            Answer = @{ Output = "windows 8`n" }
            Message = 'Docker runs Windows containers, so switch it to Linux containers'
        }
    ) {
        $script:Info = New-Answer @Answer
        Mock -ModuleName LocalCheckDocker Invoke-Process { $script:Info }
        { Get-LocalDocker } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage $Message
    }

    It 'gives the daemon one minute to answer' {
        Mock -ModuleName LocalCheckDocker Invoke-Process { New-Answer -ExitCode -1 -TimedOut } -ParameterFilter {
            $TimeoutSeconds -eq 60
        }
        $message = 'the Docker daemon does not answer within 60 seconds'
        { Get-LocalDocker } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage $message
    }
}

Describe 'Test-DockerNetworkError' {
    It 'recognises <Case>' -ForEach @(
        @{ Case = 'a name that nobody knows'; Message = 'dial tcp: lookup registry.example.test: no such host' }
        @{ Case = 'a timeout'; Message = 'Get "https://x/v2/": net/http: TLS handshake timeout' }
        @{ Case = 'too many requests'; Message = 'toomanyrequests: You have reached your pull rate limit' }
    ) {
        Test-DockerNetworkError -Message $Message | Should-BeTrue
    }

    It 'does not take <Case> for one' -ForEach @(
        @{ Case = 'an image that does not exist'; Message = 'docker.io/library/alpine:0.0.0: not found' }
        @{ Case = 'an error in a file'; Message = 'dockerfile parse error on line 3: unknown instruction: RUNN' }
        @{ Case = 'no message'; Message = '' }
    ) {
        Test-DockerNetworkError -Message $Message | Should-BeFalse
    }
}
