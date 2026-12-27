#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckDockerfile'

    function script:Invoke-Step
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Repository, [string]$Log = (New-LogFile))

        return Invoke-DockerfileStep ([pscustomobject]@{ Root = $Repository }) $Log
    }
}

Describe 'Invoke-DockerfileStep' {
    BeforeEach {
        # What docker says about a file, by its path. A file without an entry is clean.
        $script:Problem = @{}
        $script:Checked = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName LocalCheckDockerfile Get-LocalDocker {
            [pscustomobject]@{ FilePath = 'the-docker'; ProcessorCount = 16 }
        }
        Mock -ModuleName LocalCheckDockerfile Invoke-Logged {
            $file = $Arguments[2] -replace '^--file='
            $script:Checked.Add($file)
            if (-not $script:Problem.ContainsKey($file))
            {
                return 0
            }
            Add-Content -LiteralPath $Log -Value $script:Problem[$file]
            return 1
        }
    }

    It 'passes without a Dockerfile and does not ask for Docker' {
        Mock -ModuleName LocalCheckDockerfile Get-LocalDocker { throw 'asked for Docker' }
        $result = Invoke-Step (New-Repository 'plain' @{ 'docs/Dockerfile.md' = 'x'; 'MyDockerfile' = 'x' })
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString 'no Dockerfile'
    }

    It 'checks every tracked Dockerfile, in each folder and with each capital letter' {
        $repository = New-Repository 'files' @{
            'Dockerfile' = 'x'; 'dev.Dockerfile' = 'x'; 'a b/dockerfile' = 'x'; '.devcontainer/Dockerfile' = 'x'
        }
        Set-RepositoryFile $repository 'untracked.Dockerfile' 'x'
        $result = Invoke-Step $repository
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString '4 Dockerfiles'
        $Checked | Sort-Object |
            Should-BeCollection @('.devcontainer/Dockerfile', 'a b/dockerfile', 'dev.Dockerfile', 'Dockerfile')
    }

    It 'only checks, with the root as the context' {
        $script:Call = $null
        Mock -ModuleName LocalCheckDockerfile Invoke-Logged { $script:Call = @($FilePath) + $Arguments; 0 }
        $null = Invoke-Step (New-Repository 'call' @{ 'sub/Dockerfile' = 'x' })
        $Call | Should-BeCollection @('the-docker', 'build', '--check', '--file=sub/Dockerfile', '.')
    }

    It 'fails and names the files with <Case>' -ForEach @(
        @{ Case = 'a warning'; Line = 'WARNING: JSONArgsRecommended - https://docs.docker.com/go/dockerfile/rule/x/' }
        @{ Case = 'a wrong instruction'; Line = 'ERROR: dockerfile parse error on line 3: unknown instruction: RUNN' }
        @{ Case = 'an image that does not exist'; Line = 'ERROR: docker.io/library/alpine:0.0.0: not found' }
        @{ Case = 'the words of a network error in the file'; Line = '   3 | >>> RUN echo "no such host"' }
    ) {
        $Problem['b.Dockerfile'] = $Line
        $result = Invoke-Step (New-Repository 'wrong' @{ 'a.Dockerfile' = 'x'; 'b.Dockerfile' = 'x' })
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'findings in the log: b.Dockerfile'
    }

    It 'throws for a skip when a registry cannot be reached' {
        $Problem['Dockerfile'] = 'ERROR: x/y:1: failed to do request: Head "https://x": no such host', 'Dockerfile:2'
        $repository = New-Repository 'offline' @{ 'Dockerfile' = 'x' }
        $message = 'docker cannot reach a registry for Dockerfile: ERROR: x/y:1: failed to do request: *'
        { Invoke-Step $repository } |
            Should-Throw -ExceptionType ([System.Net.WebException]) -ExceptionMessage $message
    }

    It 'fails for a finding also when a registry cannot be reached for <Offline>' -ForEach @(
        @{ Offline = 'an earlier file'; First = 'ERROR: x: no such host'; Second = 'WARNING: x'; Wrong = 'b.Dockerfile' }
        @{ Offline = 'a later file'; First = 'WARNING: x'; Second = 'ERROR: x: no such host'; Wrong = 'a.Dockerfile' }
    ) {
        $Problem['a.Dockerfile'] = $First
        $Problem['b.Dockerfile'] = $Second
        $result = Invoke-Step (New-Repository 'both' @{ 'a.Dockerfile' = 'x'; 'b.Dockerfile' = 'x' })
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString "findings in the log: $Wrong"
    }
}
