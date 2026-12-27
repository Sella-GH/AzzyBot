#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckDotnet'

    $script:Current = $IsWindows ? 'Windows' : ($IsMacOS ? 'MacOS' : 'Linux')
    $script:Other = $IsWindows ? 'Linux' : 'Windows'
}

Describe 'Get-DotnetSdkVersion' {
    It 'returns the version of the installed SDK' {
        Get-DotnetSdkVersion -Path $TestDrive | Should-MatchString '^\d+\.\d+\.\d+'
    }

    It 'skips with the version of the nearest global.json when that SDK is not installed' {
        $repository = Join-Path $TestDrive 'old'
        Set-RepositoryFile $repository 'global.json' '{ "sdk": { "version": "1.0.0", "rollForward": "disable" } }'
        Set-RepositoryFile $repository 'app/keep.txt' 'x'
        { Get-DotnetSdkVersion -Path (Join-Path $repository 'app') } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage 'the .NET SDK 1.0.0 of global.json is not installed'
    }

    It 'takes a folder relative to the current location' {
        $repository = Join-Path $TestDrive 'relative'
        Set-RepositoryFile $repository 'global.json' '{ "sdk": { "version": "1.0.0", "rollForward": "disable" } }'
        Set-RepositoryFile $repository 'app/keep.txt' 'x'
        Push-Location -LiteralPath $repository
        try
        {
            { Get-DotnetSdkVersion -Path 'app' } | Should-Throw -ExceptionMessage 'the .NET SDK 1.0.0 of global.json is not installed'
        }
        finally
        {
            Pop-Location
        }
    }

    It 'skips without a version when no global.json names one' {
        Mock -ModuleName LocalCheckDotnet Invoke-Process { [pscustomobject]@{ ExitCode = 1; Output = '' } }
        $repository = Join-Path $TestDrive 'none'
        Set-RepositoryFile $repository 'global.json' '{ "test": { "runner": "Microsoft.Testing.Platform" } }'
        { Get-DotnetSdkVersion -Path $repository } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage 'the .NET SDK is not installed'
    }

    It 'skips when dotnet is not installed' {
        Mock -ModuleName LocalCheckDotnet Get-Command { $null }
        { Get-DotnetSdkVersion -Path $TestDrive } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage 'the .NET SDK is not installed'
    }
}

Describe 'the steps' {
    BeforeAll {
        $script:Context = New-TestContext
        $script:Context.Root = Join-Path $TestDrive 'repository'
        Set-RepositoryFile $script:Context.Root 'App.slnx' '<Solution />'
        Set-RepositoryFile $script:Context.Root 'tool/Tool.slnx' '<Solution />'
        Set-RepositoryFile $script:Context.Root 'tool/App.cs' 'return;'
        Set-RepositoryFile $script:Context.Root 'tests/App.Tests/App.Tests.csproj' '<Project />'

        function script:Get-Call
        {
            [CmdletBinding()]
            [OutputType([string])]
            param()

            return "$script:Folder> $script:Line"
        }
    }

    BeforeEach {
        $script:Code = 0
        Mock -ModuleName LocalCheckDotnet Get-DotnetSdkVersion { '11.0.101' }
        Mock -ModuleName LocalCheckDotnet Invoke-Logged {
            $folder = [System.IO.Path]::GetRelativePath($script:Context.Root, (Get-Location).ProviderPath)
            $script:Folder = $folder.Replace('\', '/')
            $script:Line = "$FilePath $($Arguments -join ' ')"
            $script:Variables = $Environment
            $script:Code
        }
    }

    It 'restore the solution and name the SDK' {
        $result = Invoke-DotnetRestoreStep $Context 'x.log' 'App.slnx'
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString '.NET SDK 11.0.101'
        Get-Call | Should-BeString '.> dotnet restore App.slnx'
    }

    It 'compile every project again and fail on a warning' {
        (Invoke-DotnetBuildStep $Context 'x.log' 'App.slnx' -Configuration Debug).Status | Should-BeString 'PASS'
        Get-Call | Should-BeString '.> dotnet build App.slnx -c Debug --no-restore --no-incremental -warnaserror'
    }

    It 'fail on a warning of a file-based app through the properties, because dotnet refuses the switch there' {
        (Invoke-DotnetBuildStep $Context 'x.log' 'tool/App.cs' -Configuration Release).Status | Should-BeString 'PASS'
        Get-Call | Should-BeString 'tool> dotnet build App.cs -c Release --no-restore --no-incremental -p:TreatWarningsAsErrors=true -p:MSBuildTreatWarningsAsErrors=true'
    }

    It 'run the tests of <Project> with <Option>' -ForEach @(
        @{ Project = 'App.slnx'; Option = '--solution'; Expected = '.> dotnet test --solution App.slnx -c Release --no-build --hangdump --hangdump-timeout 2m --crashdump' }
        @{ Project = 'tests/App.Tests/App.Tests.csproj'; Option = '--project'; Expected = 'tests/App.Tests> dotnet test --project App.Tests.csproj -c Release --no-build --hangdump --hangdump-timeout 2m --crashdump' }
    ) {
        (Invoke-DotnetTestStep $Context 'x.log' $Project -Configuration Release -HangTimeout 2m).Status |
            Should-BeString 'PASS'
        Get-Call | Should-BeString $Expected
    }

    It 'run <Step> in the folder of the solution, with the platform, arguments and variables of the project' -ForEach @(
        @{ Step = 'Invoke-DotnetRestoreStep'; Configuration = @{}; Expected = 'restore Tool.slnx -p:Platform=x64 --more' }
        @{ Step = 'Invoke-DotnetBuildStep'; Configuration = @{ Configuration = 'Release' }; Expected = 'build Tool.slnx -c Release -p:Platform=x64 --no-restore --no-incremental -warnaserror --more' }
        @{
            Step = 'Invoke-DotnetTestStep'
            Configuration = @{ Configuration = 'Release'; HangTimeout = '2m' }
            Expected = 'test --solution Tool.slnx -c Release -p:Platform=x64 --no-build --hangdump --hangdump-timeout 2m --crashdump --more'
        }
    ) {
        (& $Step $Context 'x.log' 'tool/Tool.slnx' @Configuration -Platform x64 -Argument '--more' -Environment @{
            UPDATE = $null
        } -OperatingSystem $Current).Status | Should-BeString 'PASS'
        Get-Call | Should-BeString "tool> dotnet $Expected"
        $Variables.Keys | Should-BeString 'UPDATE'
    }

    It 'fail with the exit code and return to the folder of the run' {
        $before = (Get-Location).ProviderPath
        $script:Code = 3
        $result = Invoke-DotnetBuildStep $Context 'x.log' 'tool/Tool.slnx' -Configuration Release
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'exit code 3'
        (Get-Location).ProviderPath | Should-BeString $before
    }

    It 'fail without the solution' {
        $result = Invoke-DotnetRestoreStep $Context 'x.log' 'Gone.slnx'
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'Gone.slnx does not exist'
    }

    It 'skip on another operating system without a call of dotnet' {
        { Invoke-DotnetBuildStep $Context 'x.log' 'App.slnx' -Configuration Release -OperatingSystem $Other } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage "it builds on $Other only"
        Should-Invoke Invoke-Logged -ModuleName LocalCheckDotnet -Times 0 -Exactly
    }

    It 'are skipped in a run when the SDK is missing' {
        Mock -ModuleName LocalCheckDotnet Get-DotnetSdkVersion { throw [System.NotSupportedException]::new('the .NET SDK is not installed') }
        $action = { param($Context, $Log) Invoke-DotnetRestoreStep $Context $Log 'App.slnx' }
        $row = Invoke-LocalCheckStep -Context $Context -Step ([pscustomobject]@{
                Name = 'Restore'
                Action = $action
                MaySkip = ''
                LogName = 'restore.log'
            }) 6> $null
        $row.Status | Should-BeString 'SKIP'
        $row.Detail | Should-BeString 'the .NET SDK is not installed'
    }
}
