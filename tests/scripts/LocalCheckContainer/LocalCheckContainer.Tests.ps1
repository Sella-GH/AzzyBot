#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

# The tests of the script tests on Linux cover the clone, the pull, the mount and the removal of the container
BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckContainer', 'LocalCheckTools'
}

Describe 'Invoke-CommitContainer' {
    BeforeEach {
        $script:Pull = 0
        $script:Pin = Get-ToolPin -Name 'script-test-image'
        $script:Request = @{
            Root = New-Repository 'container'
            Log = New-LogFile
            ImagePin = 'script-test-image'
            ContainerName = 'the-name'
            CommandList = 'one', 'two'
        }
        Mock -ModuleName LocalCheckContainer Get-LocalDocker { [pscustomobject]@{ FilePath = 'the-docker'; ProcessorCount = 4 } }
        Mock -ModuleName LocalCheckContainer Invoke-Process {
            [pscustomobject]@{ ExitCode = $ArgumentList[0] -eq 'image' ? $script:Pull : 0 }
        }
        Mock -ModuleName LocalCheckContainer Invoke-Logged { $script:Run = $Arguments; 7 }
    }

    It 'runs the commands behind the clone, without a volume or an argument, and returns the exit code' {
        $result = Invoke-CommitContainer @Request
        $result.ExitCode | Should-Be 7
        $result.Pulled | Should-BeTrue
        $result.ImageVersion | Should-BeString $Pin.version
        @($Run | Where-Object { $_ -eq '--mount' }).Count | Should-Be 1
        $Run[-4] | Should-BeLikeString '*git checkout -q -B script-test "$1" && one && two'
        $Run[-3..-1] | Should-BeCollection @('bash', (git -C $Request.Root rev-parse HEAD), '4')
    }

    It 'returns the exit code of a pull that failed and runs nothing' {
        $script:Pull = 1
        Mock -ModuleName LocalCheckContainer Invoke-Logged { Add-Content -LiteralPath $Log -Value 'x: not found'; 3 }
        $result = Invoke-CommitContainer @Request
        $result.ExitCode | Should-Be 3
        $result.Pulled | Should-BeFalse
        Should-Invoke Invoke-Logged -ModuleName LocalCheckContainer -Times 1 -Exactly
    }
}
