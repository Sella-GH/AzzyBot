#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckCommon', 'LocalCheckTools', 'LocalCheckCodeQL'
}

Describe 'Read-CodeQLPack' {
    It 'reads the packs of every language as name@version and leaves out the other keys' {
        $path = Join-Path $TestDrive 'config.yml'
        Set-Content -Path $path -Value @(
            'name: "x"', '', 'packs:', '  csharp:', '    - a/b@1.2.3', '    - c/d@~2.0.0:path/to/queries', '',
            'threat-models: [ local ]', 'paths:', '  - src'
        )
        Read-CodeQLPack -Path $path | Should-BeCollection @('a/b@1.2.3', 'c/d@~2.0.0:path/to/queries')
    }

    It 'reads past the comments and the quotation marks of the file' {
        $path = Join-Path $TestDrive 'config.yml'
        Set-Content -Path $path -Value @(
            'packs: # pinned', '  csharp:', '    - a/b@1.2.3 # why', '# a comment at the start of the line',
            '    # - e/f@3.0.0', "    - 'c/d@2.0.0'", '    - "g/h@4.0.0"'
        )
        Read-CodeQLPack -Path $path | Should-BeCollection @('a/b@1.2.3', 'c/d@2.0.0', 'g/h@4.0.0')
    }

    It 'refuses a pack without a version: <Pack>' -ForEach @(
        @{ Pack = 'a/b' }
        @{ Pack = 'a/b # why' }
        @{ Pack = 'a/b:path/to/queries' }
    ) {
        $path = Join-Path $TestDrive 'config.yml'
        Set-Content -Path $path -Value @('packs:', '  csharp:', '    - a/b@1.2.3', "    - $Pack")
        { Read-CodeQLPack -Path $path } | Should-Throw -ExceptionMessage "The pack $(($Pack -split ' ')[0]) in * has no version*"
    }

    It 'reads a file in a folder whose name is a pattern' {
        $folder = New-Item -ItemType Directory -Force -Path (Join-Path $TestDrive 'a[1]')
        $path = Join-Path $folder.FullName 'config.yml'
        Set-Content -LiteralPath $path -Value @('packs:', '  - a/b@1.2.3')
        Read-CodeQLPack -Path $path | Should-BeCollection @('a/b@1.2.3')
    }

    It 'finds the three pinned packs in the configuration of the repository' {
        Read-CodeQLPack -Path (Join-Path $PSScriptRoot '../../../.github/codeql/codeql-config.yml') |
            Should-BeCollection -Count 3
    }
}

Describe 'Invoke-CodeQLStep' {
    BeforeEach {
        Mock -ModuleName LocalCheckCodeQL Initialize-LocalCheckWorkDirectory { $TestDrive }
        Mock -ModuleName LocalCheckCodeQL Initialize-LocalCheckStorageRoot { $null }
        # The step reads its configuration by paths from the root of the repository
        $script:Repository = Join-Path $TestDrive 'repository'
        $null = New-Item -ItemType Directory -Force -Path (Join-Path $Repository '.github/codeql')
        Set-Content -Path (Join-Path $Repository '.github/codeql/sarif-filter.txt') -Value '-**/obj/**'
        Set-Content -Path (Join-Path $Repository '.github/codeql/codeql-config.yml') -Value @(
            'packs:', '  csharp:', '    - a/one@1.0.0', '    - a/two@1.0.0', '    - a/three@1.0.0'
        )
        $script:Build = @{ BuildCommand = 'dotnet build Sample.slnx --no-incremental' }
        Push-Location $Repository
    }

    AfterEach {
        Pop-Location
    }

    It 'skips on a platform without a pinned download' {
        Mock -ModuleName LocalCheckCodeQL Install-PinnedTool { throw [System.NotSupportedException]::new('no pinned download') }
        (Invoke-CodeQLStep (New-TestContext) (New-LogFile) @Build).Status | Should-BeString 'SKIP'
    }

    It 'fails on a checksum that does not match' {
        Mock -ModuleName LocalCheckCodeQL Install-PinnedTool { throw [System.IO.InvalidDataException]::new('checksum mismatch') }
        $result = Invoke-CodeQLStep (New-TestContext) (New-LogFile) @Build
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'checksum mismatch'
    }

    It 'passes any other error of the tool lookup on, which fails the step in the run' {
        Mock -ModuleName LocalCheckCodeQL Install-PinnedTool { throw [System.InvalidOperationException]::new('a defect') }
        { Invoke-CodeQLStep (New-TestContext) (New-LogFile) @Build } | Should-Throw -ExceptionMessage 'a defect'
    }

    It 'keeps its result when the work folder cannot be deleted' -Skip:(-not $IsWindows) {
        Mock -ModuleName LocalCheckCodeQL Install-PinnedTool { 'codeql' }
        # A folder of its own, because what stays behind would count as a leftover in another test
        Mock -ModuleName LocalCheckCodeQL Initialize-LocalCheckWorkDirectory { Join-Path $TestDrive 'locked' }
        $script:Held = $null
        Mock -ModuleName LocalCheckCodeQL Invoke-Logged {
            if ($Arguments -contains '--language=csharp')
            {
                # Windows deletes no file that is open
                $script:Held = [System.IO.File]::Open((Join-Path $Environment.TMP 'held'), 'Create', 'Write', 'None')
            }
            return $Arguments -contains '--language=actions' ? 1 : 0
        }
        try
        {
            $result = Invoke-CodeQLStep (New-TestContext) (New-LogFile) @Build 2> $null
        }
        finally
        {
            $script:Held.Dispose()
        }

        $result.Detail | Should-BeString 'database create for actions failed (exit code 1)'
    }

    It 'fails before any download when the configuration has a pack without a version' {
        Mock -ModuleName LocalCheckCodeQL Install-PinnedTool { 'codeql' }
        Mock -ModuleName LocalCheckCodeQL Invoke-Logged { 0 }
        Set-Content -Path '.github/codeql/codeql-config.yml' -Value @('packs:', '  csharp:', '    - a/b')
        $result = Invoke-CodeQLStep (New-TestContext) (New-LogFile) @Build

        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeLikeString '*a/b*has no version*'
        Should-Invoke Install-PinnedTool -ModuleName LocalCheckCodeQL -Times 0 -Exactly
        Should-Invoke Invoke-Logged -ModuleName LocalCheckCodeQL -Times 0 -Exactly
    }

    It 'fails when the database of the workflows cannot be created, and allows scripts only for that call' {
        Mock -ModuleName LocalCheckCodeQL Install-PinnedTool { 'codeql' }
        Mock -ModuleName LocalCheckCodeQL Invoke-Logged {
            # Not every call passes an environment
            $policy = $null
            if ($PesterBoundParameters.ContainsKey('Environment'))
            {
                $policy = $Environment['PSExecutionPolicyPreference']
            }
            if ($Arguments -contains '--language=actions')
            {
                $script:PolicyOfTheActionsCall = $policy
                return 1
            }
            $script:PolicyOfOtherCalls += @($policy)
            if ($Arguments -contains '--language=csharp')
            {
                $script:EnvironmentOfTheBuild = $Environment
                $script:CommandOfTheBuild = $Arguments[[array]::IndexOf($Arguments, '--command') + 1]
                $script:TemporaryFolderExisted = Test-Path -LiteralPath $Environment.TMP -PathType Container
            }
            return 0
        }
        $script:PolicyOfOtherCalls = @()
        $script:EnvironmentOfTheBuild = @{}
        $script:TemporaryFolderExisted = $false
        $context = New-TestContext
        $result = Invoke-CodeQLStep $context (New-LogFile) @Build

        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'database create for actions failed (exit code 1)'
        $script:PolicyOfTheActionsCall | Should-BeString 'Bypass'
        $script:PolicyOfOtherCalls | Should-NotContainCollection 'Bypass'
        $script:CommandOfTheBuild | Should-BeString $Build.BuildCommand
        $script:EnvironmentOfTheBuild.Keys | Sort-Object |
            Should-BeCollection @('MSBUILDDISABLENODEREUSE', 'TEMP', 'TMP', 'TMPDIR')
        $script:EnvironmentOfTheBuild.MSBUILDDISABLENODEREUSE | Should-BeString '1'
        $script:EnvironmentOfTheBuild.TMP | Should-BeLikeString '*codeql-*temp'
        $script:EnvironmentOfTheBuild.TEMP | Should-BeString $script:EnvironmentOfTheBuild.TMP
        $script:EnvironmentOfTheBuild.TMPDIR | Should-BeString $script:EnvironmentOfTheBuild.TMP
        $script:TemporaryFolderExisted | Should-BeTrue
        Should-Invoke Initialize-LocalCheckWorkDirectory -ModuleName LocalCheckCodeQL -Times 1 -Exactly
        Get-ChildItem -Path $TestDrive -Filter 'codeql-????????-*' | Should-BeCollection @()
        Should-Invoke Invoke-Logged -ModuleName LocalCheckCodeQL -ParameterFilter { $Arguments -contains 'a/one@1.0.0' }
    }

    It 'keeps the caches of the CLI <Where>' -ForEach @(
        @{ Where = 'in its default folder without a storage root'; WithRoot = $false }
        @{ Where = 'under the storage root in every call'; WithRoot = $true }
    ) {
        $root = Join-Path $TestDrive 'storage'
        if ($WithRoot)
        {
            Mock -ModuleName LocalCheckCodeQL Initialize-LocalCheckStorageRoot { $root }.GetNewClosure()
        }
        Mock -ModuleName LocalCheckCodeQL Install-PinnedTool { 'codeql' }
        $script:CodeQLCalls = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName LocalCheckCodeQL Invoke-Logged {
            $script:CodeQLCalls.Add($Arguments -join ' ')
            $output = $Arguments | Where-Object { $_ -like '--output=*' }
            if ($output)
            {
                Set-Content -Path $output.Substring('--output='.Length) -Value '{ "runs": [] }'
            }
            return 0
        }
        $context = New-TestContext
        $null = Invoke-CodeQLStep $context (New-LogFile) @Build

        $script:CodeQLCalls | Should-BeCollection -Count 7
        $option = "--common-caches=$(Join-Path $root 'tools/codeql-caches')"
        @($script:CodeQLCalls | Where-Object { $_.Contains('--common-caches') }) |
            Should-BeCollection -Count ($WithRoot ? 7 : 0)
        @($script:CodeQLCalls | Where-Object { $_.Contains($option) }) | Should-BeCollection -Count ($WithRoot ? 7 : 0)
    }
}
