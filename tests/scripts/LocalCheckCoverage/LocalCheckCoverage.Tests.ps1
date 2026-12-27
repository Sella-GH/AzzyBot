#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckCoverage'

    # A report as the coverage extension writes it: absolute or mapped paths and no sources
    function script:New-CoverageXml
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$SourceFile, [int]$Valid = 1000, [string]$Rate = '0.98765')

        $classes = $SourceFile | ForEach-Object { "<class line-rate=`"1`" name=`"C`" filename=`"$_`"><methods /><lines><line number=`"3`" hits=`"1`" branch=`"False`" /></lines></class>" }
        return "<?xml version=`"1.0`" encoding=`"utf-8`"?><coverage line-rate=`"$Rate`" lines-valid=`"$Valid`"><packages><package name=`"App`"><classes>$($classes -join '')</classes></package></packages></coverage>"
    }
}

Describe 'ConvertTo-RepositoryCoverageReport' {
    BeforeEach {
        $script:Repository = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:Source = Join-Path $script:Repository 'in.xml'
        $script:Destination = Join-Path $script:Repository 'artifacts/coverage/out.xml'
    }

    It 'writes paths relative to the repository with forward slashes and returns the share of the covered lines' {
        $files = @('src/App/A.cs', 'src/App/Admin/B.g.cs')
        Set-RepositoryFile $script:Repository 'in.xml' (New-CoverageXml @(
                $files | ForEach-Object { [System.IO.Path]::GetFullPath((Join-Path $script:Repository $_)) }
            ))
        ConvertTo-RepositoryCoverageReport -Root $Repository -Path $Source -Destination $Destination |
            Should-Be 0.98765
        $report = [xml](Get-Content -LiteralPath $script:Destination -Raw)
        @($report.SelectNodes('//class') | ForEach-Object { $_.GetAttribute('filename') }) | Should-BeCollection $files
        $report.coverage.FirstChild.Name | Should-BeString 'sources'
        $report.coverage.sources.source | Should-BeString '.'
        @($report.SelectNodes('//line')).Count | Should-Be 2
    }

    It 'takes paths relative to the current location' {
        Set-RepositoryFile $script:Repository 'in.xml' (New-CoverageXml @(
                [System.IO.Path]::GetFullPath((Join-Path $script:Repository 'src/App/A.cs'))
            ))
        Push-Location -LiteralPath $script:Repository
        try
        {
            ConvertTo-RepositoryCoverageReport -Root '.' -Path 'in.xml' -Destination 'artifacts/coverage/out.xml' |
                Should-Be 0.98765
        }
        finally
        {
            Pop-Location
        }
        ([xml](Get-Content -LiteralPath $script:Destination -Raw)).SelectSingleNode('//class').GetAttribute('filename') |
            Should-BeString 'src/App/A.cs'
    }

    Context 'with the paths of PathMap' {
        BeforeEach {
            $null = New-Item -ItemType Directory -Path $script:Repository -Force
            git -C $script:Repository init --quiet
            foreach ($file in 'src/App/App.csproj', 'src/App/Admin/A.cs', 'tools/Tool/Tool.csproj',
                'other/Tool/Tool.csproj', 'other/Tool/Twice.cs', 'tools/Tool/Twice.cs', 'tools/Tool/Once.cs',
                'Root.csproj', 'Main.cs')
            {
                Set-RepositoryFile $script:Repository $file 'content'
            }
        }

        It 'finds the file of <Mapped>' -ForEach @(
            @{ Mapped = './App/Admin/A.cs'; Expected = 'src/App/Admin/A.cs' }
            @{ Mapped = './App\Admin\A.cs'; Expected = 'src/App/Admin/A.cs' }
            @{ Mapped = './src/App/Admin/A.cs'; Expected = 'src/App/Admin/A.cs' }
            @{ Mapped = './Tool/Once.cs'; Expected = 'tools/Tool/Once.cs' }
            @{ Mapped = './Root/Main.cs'; Expected = 'Main.cs' }
        ) {
            Set-RepositoryFile $script:Repository 'in.xml' (New-CoverageXml @($Mapped))
            ConvertTo-RepositoryCoverageReport -Root $Repository -Path $Source -Destination $Destination |
                Should-Be 0.98765
            ([xml](Get-Content -LiteralPath $script:Destination -Raw)).SelectSingleNode('//class').GetAttribute('filename') |
                Should-BeString $Expected
        }

        It 'refuses <Mapped>, because <Reason>' -ForEach @(
            @{ Mapped = './Tool/Twice.cs'; Reason = 'two projects have it' }
            @{ Mapped = './App/Gone.cs'; Reason = 'it does not exist' }
        ) {
            Set-RepositoryFile $script:Repository 'in.xml' (New-CoverageXml @($Mapped))
            {
                ConvertTo-RepositoryCoverageReport -Root $Repository -Path $Source -Destination $Destination
            } | Should-Throw -ExceptionMessage "*no file or several files*$Mapped"
            Test-Path $script:Destination | Should-BeFalse
        }
    }

    It 'refuses a file outside the repository' {
        Set-RepositoryFile $script:Repository 'in.xml' (New-CoverageXml @(Join-Path $TestDrive 'elsewhere/A.cs'))
        {
            ConvertTo-RepositoryCoverageReport -Root $Repository -Path $Source -Destination $Destination
        } | Should-Throw -ExceptionMessage '*outside the repository*A.cs'
        Test-Path $script:Destination | Should-BeFalse
    }

    It 'refuses a report without a line' {
        Set-RepositoryFile $script:Repository 'in.xml' (New-CoverageXml @() -Valid 0)
        {
            ConvertTo-RepositoryCoverageReport -Root $Repository -Path $Source -Destination $Destination
        } | Should-Throw -ExceptionMessage '*holds no line*'
        Test-Path $script:Destination | Should-BeFalse
    }
}

Describe 'Invoke-CoverageStep' {
    BeforeEach {
        $script:Context = New-TestContext
        $script:Context.Root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:Log = Join-Path $script:Context.LogDirectory 'coverage.log'
        $script:Report = Join-Path $script:Context.Root 'artifacts/coverage/coverage.cobertura.xml'
        Set-RepositoryFile $script:Context.Root 'artifacts/coverage/coverage.cobertura.xml' 'the report of an earlier run'
        Set-RepositoryFile $script:Context.Root 'tests/code-coverage.xml' '<Configuration />'
        Mock -ModuleName LocalCheckCoverage Invoke-DotnetStep { [pscustomobject]@{ Status = 'PASS'; Detail = '.NET SDK 11.0.101' } }

        # Writes a report as dotnet test leaves it in the results folder of the step
        function script:Set-Report
        {
            [CmdletBinding()]
            param([string[]]$ReportName)

            foreach ($file in $ReportName)
            {
                Set-RepositoryFile $script:Context.LogDirectory "coverage/$file.cobertura.xml" (New-CoverageXml @(
                        Join-Path $script:Context.Root 'src/App/A.cs'
                    ))
            }
        }
    }

    It 'takes the merged report of several test projects' {
        Set-Report 'one', 'two', 'merged/all'
        $option = @{ Configuration = 'Release'; HangTimeout = '2m'; Platform = 'x64' }
        $result = Invoke-CoverageStep $Context $Log 'App.slnx' @option -Arguments '--filter-not-trait', 'Category=Slow'
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString '98.8 % of the lines covered, artifacts/coverage/coverage.cobertura.xml'
        ([xml](Get-Content -LiteralPath $Report -Raw)).SelectSingleNode('//class').GetAttribute('filename') |
            Should-BeString 'src/App/A.cs'
        Should-Invoke Invoke-DotnetStep -ModuleName LocalCheckCoverage -Times 1 -Exactly -ParameterFilter {
            $Project -eq 'App.slnx' -and ($Arguments -join ' ') -eq "test --solution App.slnx -c Release -p:Platform=x64 --no-build --hangdump --hangdump-timeout 2m --crashdump --results-directory $(Join-Path $script:Context.LogDirectory 'coverage') --coverage --coverage-output-format cobertura --coverage-settings $(Join-Path $script:Context.Root 'tests/code-coverage.xml') --filter-not-trait Category=Slow"
        }
    }

    It 'takes the only report of one test project, which dotnet test does not merge' {
        Set-Report 'one'
        $project = 'tests/App.Tests/App.Tests.csproj'
        $result = Invoke-CoverageStep $Context $Log $project -Configuration Release -HangTimeout 2m
        $result.Status | Should-BeString 'PASS'
        Test-Path -LiteralPath $Report | Should-BeTrue
    }

    It 'fails with <Count> reports and leaves no old report behind' -ForEach @(
        @{ Count = 0; File = @() }, @{ Count = 2; File = @('one', 'two') }
    ) {
        Set-Report $File
        $result = Invoke-CoverageStep $Context $Log 'App.slnx' -Configuration Release -HangTimeout 2m
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeLikeString "*found $Count"
        Test-Path -LiteralPath $Report | Should-BeFalse
    }

    It 'fails with the tests and leaves no old report behind' {
        Mock -ModuleName LocalCheckCoverage Invoke-DotnetStep { [pscustomobject]@{ Status = 'FAIL'; Detail = 'exit code 2' } }
        Set-Report 'merged/all'
        $result = Invoke-CoverageStep $Context $Log 'App.slnx' -Configuration Release -HangTimeout 2m
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'exit code 2'
        Test-Path -LiteralPath $Report | Should-BeFalse
    }

    It 'fails without its settings and runs no test' {
        $result = Invoke-CoverageStep $Context $Log 'App.slnx' -Configuration Release -HangTimeout 2m -SettingsFile 'tests/gone.xml'
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'tests/gone.xml does not exist'
        Should-Invoke Invoke-DotnetStep -ModuleName LocalCheckCoverage -Times 0 -Exactly
    }
}
