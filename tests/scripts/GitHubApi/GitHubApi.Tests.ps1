#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'GitHubApi'
}

Describe 'Select-NewestStableTag' {
    It 'picks <Expected> for <Name>' -ForEach @(
        @{ Name = 'the highest release'; Tag = @('0.23.9', '0.24.1', '0.24.0'); Expected = '0.24.1' }
        @{ Name = 'numbers that sort as numbers, not as text'; Tag = @('0.9.0', '0.10.0', '0.2.5'); Expected = '0.10.0' }
        @{
            Name = 'names of which some are no release'
            Tag = @('0.25.0-rc1', 'latest', 'v1', '0.24.1', 'v0.30.0', '1.0')
            Expected = '0.24.1'
        }
    ) {
        Select-NewestStableTag -Names $Tag | Should-BeString $Expected
    }

    It 'returns $null when no name is a release' {
        Select-NewestStableTag -Names @('latest', '0.25.0-rc1') | Should-BeNull
        Select-NewestStableTag -Names @() | Should-BeNull
    }
}

Describe 'Invoke-GitHubApi' {
    BeforeEach {
        Mock -ModuleName GitHubApi Find-Gh { 'gh' }
        Mock -ModuleName GitHubApi Invoke-RestMethod { [pscustomobject]@{ from = 'rest' } }
    }

    It 'parses the output of gh api when gh succeeds' {
        Mock -ModuleName GitHubApi Invoke-Gh {
            [pscustomobject]@{ ExitCode = 0; Output = '{"from":"gh"}'; Error = ''; Lines = @('{"from":"gh"}') }
        }
        (Invoke-GitHubApi -Uri 'repos/o/r/tags' -WorkingDirectory $TestDrive).from | Should-BeString 'gh'
        Should-Invoke Invoke-Gh -ModuleName GitHubApi -Times 1 -ParameterFilter {
            $ArgumentList[0] -eq 'api' -and $ArgumentList[1] -eq 'repos/o/r/tags'
        }
        Should-Invoke Invoke-RestMethod -ModuleName GitHubApi -Times 0
    }

    It 'falls back to the GitHub API when gh fails' {
        Mock -ModuleName GitHubApi Invoke-Gh {
            [pscustomobject]@{ ExitCode = 1; Output = ''; Error = 'no login'; Lines = @('no login') }
        }
        (Invoke-GitHubApi -Uri 'repos/o/r/tags' -WorkingDirectory $TestDrive).from | Should-BeString 'rest'
        Should-Invoke Invoke-RestMethod -ModuleName GitHubApi -Times 1 -ParameterFilter { $Uri -eq 'https://api.github.com/repos/o/r/tags' }
    }

    It 'goes to the GitHub API when gh is not installed' {
        Mock -ModuleName GitHubApi Find-Gh { $null }
        Mock -ModuleName GitHubApi Invoke-Gh { throw 'must not run' }
        (Invoke-GitHubApi -Uri 'repos/o/r/tags' -WorkingDirectory $TestDrive).from | Should-BeString 'rest'
    }

    It 'returns the elements of a list, which Invoke-RestMethod writes as one object' {
        Mock -ModuleName GitHubApi Find-Gh { $null }
        # An array around the list makes the mock write it as one object, as Invoke-RestMethod does
        Mock -ModuleName GitHubApi Invoke-RestMethod { @(, @([pscustomobject]@{ name = 'a' }, [pscustomobject]@{ name = 'b' })) }
        @(Invoke-GitHubApi -Uri 'repos/o/r/tags' -WorkingDirectory $TestDrive).Count | Should-Be 2
    }
}
