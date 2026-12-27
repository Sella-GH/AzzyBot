#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'GhCommand'
}

Describe 'Invoke-Gh' {
    It 'runs gh in the folder with the arguments and trims the output and the error' {
        Mock -ModuleName GhCommand Invoke-Process {
            [pscustomobject]@{ ExitCode = 0; Output = " out`n"; Error = " err`n"; Lines = @('out', 'err') }
        }

        $result = Invoke-Gh -Path $TestDrive -ArgumentList @('pr', 'list')

        $result.ExitCode | Should-Be 0
        $result.Output | Should-BeString 'out'
        $result.Error | Should-BeString 'err'
        $result.Lines | Should-BeCollection @('out', 'err')
        Should-Invoke Invoke-Process -ModuleName GhCommand -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'gh' -and $WorkingDirectory -eq $TestDrive -and ($ArgumentList -join ' ') -eq 'pr list'
        }
    }

    It 'returns a nonzero exit code to the caller instead of throwing' {
        Mock -ModuleName GhCommand Invoke-Process {
            [pscustomobject]@{ ExitCode = 4; Output = ''; Error = 'not logged in'; Lines = @('not logged in') }
        }

        (Invoke-Gh -Path $TestDrive -ArgumentList @('api', 'user')).ExitCode | Should-Be 4
    }
}

Describe 'Find-Gh' {
    It 'returns the path of gh when it is on PATH, and nothing otherwise' {
        Mock -ModuleName GhCommand Get-Command { [pscustomobject]@{ Source = 'C:/tools/gh' } }
        Find-Gh | Should-BeString 'C:/tools/gh'

        Mock -ModuleName GhCommand Get-Command { $null }
        Find-Gh | Should-BeNull
    }
}

Describe 'Invoke-GhOrThrow' {
    It 'returns the output of a gh that succeeds' {
        Mock -ModuleName GhCommand Invoke-Process { [pscustomobject]@{ ExitCode = 0; Output = " out`n"; Error = ''; Lines = @('out') } }

        Invoke-GhOrThrow -Path $TestDrive -ArgumentList @('api', 'user') | Should-BeString 'out'
    }

    It 'throws with the arguments, the exit code and what gh wrote' {
        Mock -ModuleName GhCommand Invoke-Process { [pscustomobject]@{ ExitCode = 1; Output = ''; Error = 'HTTP 502'; Lines = @('HTTP 502') } }

        { Invoke-GhOrThrow -Path $TestDrive -ArgumentList @('api', 'user') } |
            Should-Throw -ExceptionType ([System.InvalidOperationException]) -ExceptionMessage 'gh api user failed (exit code 1): HTTP 502'
    }
}

Describe 'Get-GhRepository' {
    It 'returns the given name without asking gh' {
        Mock -ModuleName GhCommand Invoke-Process { throw 'gh was started' }

        Get-GhRepository -Path $TestDrive -Repository 'example/project' | Should-BeString 'example/project'
    }

    It 'takes the repository of the checkout from gh without a name' {
        Mock -ModuleName GhCommand Invoke-Process { [pscustomobject]@{ ExitCode = 0; Output = "example/checkout`n"; Error = ''; Lines = @() } }

        Get-GhRepository -Path $TestDrive | Should-BeString 'example/checkout'
        Should-Invoke Invoke-Process -ModuleName GhCommand -Times 1 -Exactly -ParameterFilter {
            ($ArgumentList -join ' ') -ceq 'repo view --json nameWithOwner --jq .nameWithOwner' -and $WorkingDirectory -eq $TestDrive
        }
    }

    It 'refuses a name that is not owner and name: <Name>' -ForEach @(
        @{ Name = 'project' }
        @{ Name = 'example/project/extra' }
        @{ Name = 'example/project?x=1' }
    ) {
        { Get-GhRepository -Path $TestDrive -Repository $Name } |
            Should-Throw -ExceptionMessage "The repository '$Name' is not of the form owner/name."
    }
}
