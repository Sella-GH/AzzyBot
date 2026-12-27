#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckPester', 'LocalCheckRun'

    $script:Repository = Join-Path $TestDrive 'repository'
    foreach ($folder in 'DocsCheck', 'DocsCheckIndex', 'GitCommand', 'PathGlob')
    {
        $null = New-Item -ItemType Directory -Path (Join-Path $Repository "tests/scripts/$folder") -Force
    }
    $script:DocsFolder = @('tests/scripts/DocsCheck', 'tests/scripts/DocsCheckIndex', 'tests/scripts/PathGlob')
}

Describe 'Get-LocalCheckDocsTestPath' {
    It 'names the folders of the documentation check that the repository has' {
        Get-LocalCheckDocsTestPath -Root $Repository | Should-BeCollection $DocsFolder
        Get-LocalCheckDocsTestPath -Root $TestDrive | Should-BeCollection -Count 0
    }
}

Describe 'Get-LocalCheckTestFolderName' {
    It 'names the folders with a test file, and none when a test lies beside them' {
        $repository = New-Repository 'names' @{
            'tests/scripts/B/Deep/b.Tests.ps1' = 'x'
            'tests/scripts/A/a.Tests.ps1' = 'x'
            'tests/scripts/Data/list.txt' = 'x'
        }
        Get-LocalCheckTestFolderName -Root $repository | Should-BeCollection @('tests/scripts/A', 'tests/scripts/B')
        Set-RepositoryFile $repository 'tests/scripts/own.Tests.ps1' 'x'
        Get-LocalCheckTestFolderName -Root $repository | Should-BeCollection -Count 0
        Get-LocalCheckTestFolderName -Root (New-Repository 'plain') | Should-BeCollection -Count 0
    }
}

Describe 'Get-LocalCheckFolderPart' {
    It 'gives <Case> the parts <Expected>' -ForEach @(
        @{ Case = 'no folder'; Folder = @(); Expected = @() }
        @{ Case = 'a folder of the documentation check'; Folder = @('tests/scripts/PathGlob'); Expected = @('docs', 'linux') }
        @{ Case = 'another folder'; Folder = @('tests/scripts/GitCommand'); Expected = @('pester', 'linux') }
        @{
            Case = 'both kinds'
            Folder = @('tests/scripts/DocsCheck', 'tests/scripts/GitCommand')
            Expected = @('docs', 'pester', 'linux')
        }
        @{ Case = 'tests/scripts'; Folder = @('tests/scripts'); Expected = @('docs', 'pester', 'linux') }
    ) {
        Get-LocalCheckFolderPart -Folders $Folder | Should-BeCollection $Expected
    }
}

Describe 'Get-LocalCheckPesterPlan' {
    It 'plans <Case>' -ForEach @(
        @{
            Case = 'all folders for both parts'
            Part = @('docs', 'pester')
            Folder = @('tests/scripts')
            Docs = @('tests/scripts/DocsCheck', 'tests/scripts/DocsCheckIndex', 'tests/scripts/PathGlob')
            Pester = @('tests/scripts')
            Exclude = @('tests/scripts/DocsCheck', 'tests/scripts/DocsCheckIndex', 'tests/scripts/PathGlob')
            Ran = @('tests/scripts')
        }
        @{
            Case = 'all folders for the part pester'
            Part = @('pester')
            Folder = @('tests/scripts')
            Docs = @()
            Pester = @('tests/scripts')
            Exclude = @()
            Ran = @('tests/scripts')
        }
        @{
            Case = 'all folders for the part docs'
            Part = @('docs')
            Folder = @('tests/scripts')
            Docs = @('tests/scripts/DocsCheck', 'tests/scripts/DocsCheckIndex', 'tests/scripts/PathGlob')
            Pester = @()
            Exclude = @()
            Ran = @('tests/scripts/DocsCheck', 'tests/scripts/DocsCheckIndex', 'tests/scripts/PathGlob')
        }
        @{
            Case = 'some folders for both parts'
            Part = @('docs', 'pester')
            Folder = @('tests/scripts/PathGlob', 'tests/scripts/GitCommand')
            Docs = @('tests/scripts/PathGlob')
            Pester = @('tests/scripts/GitCommand')
            Exclude = @()
            Ran = @('tests/scripts/GitCommand', 'tests/scripts/PathGlob')
        }
        @{
            Case = 'a folder of the documentation check for the part pester'
            Part = @('pester')
            Folder = @('tests/scripts/PathGlob')
            Docs = @()
            Pester = @('tests/scripts/PathGlob')
            Exclude = @()
            Ran = @('tests/scripts/PathGlob')
        }
        @{
            Case = 'nothing for another part'
            Part = @('build')
            Folder = @('tests/scripts')
            Docs = @()
            Pester = @()
            Exclude = @()
            Ran = @()
        }
    ) {
        $plan = Get-LocalCheckPesterPlan -Root $Repository -Part $Part -Folders $Folder
        $plan.Docs | Should-BeCollection $Docs
        $plan.Pester | Should-BeCollection $Pester
        $plan.Exclude | Should-BeCollection $Exclude
        $plan.Ran | Should-BeCollection $Ran
        $plan.Linux | Should-BeCollection $Ran
    }

    It 'gives the step on Linux folders of its own, also none' {
        $plan = { param($Folder) Get-LocalCheckPesterPlan -Root $Repository -Part 'pester' -Folders 'tests/scripts/GitCommand' -LinuxFolders $Folder }
        (& $plan @('tests/scripts/PathGlob')).Linux | Should-BeCollection @('tests/scripts/PathGlob')
        (& $plan @()).Linux | Should-BeCollection -Count 0
        (& $plan @()).Ran | Should-BeCollection @('tests/scripts/GitCommand')
    }
}

Describe 'Get-LocalCheckMissingFolder' {
    It 'finds <Missing> missing for the folders <Folder> and the need <Needed>' -ForEach @(
        @{ Folder = @('tests/scripts/B', 'tests/scripts/A'); Needed = @('tests/scripts/A'); Missing = @() }
        @{ Folder = @('tests/scripts/B'); Needed = @('tests/scripts/A'); Missing = @('tests/scripts/A') }
        @{ Folder = @('tests/scripts'); Needed = @('tests/scripts/A', 'tests/scripts/B'); Missing = @() }
        @{ Folder = @('tests/scripts/A'); Needed = @('tests/scripts/A/sub'); Missing = @() }
        @{ Folder = @('tests/scripts/A'); Needed = @('tests/scripts/AB'); Missing = @('tests/scripts/AB') }
        @{ Folder = @('tests/scripts/A', 'tests/scripts/B'); Needed = @('tests/scripts'); Missing = @('tests/scripts') }
        @{ Folder = @('tests/scripts'); Needed = @('tests/scripts'); Missing = @() }
        @{ Folder = @(); Needed = @(); Missing = @() }
        @{ Folder = @(); Needed = @('tests/scripts/A'); Missing = @('tests/scripts/A') }
        @{ Folder = @('tests/scripts/a'); Needed = @('tests/scripts/A/sub'); Missing = @() }
        @{ Folder = @('tests/scripts/v1.'); Needed = @('tests/scripts/v1./sub'); Missing = @() }
        @{ Folder = @('tests/scripts/v1.'); Needed = @('tests/scripts/v1x/sub'); Missing = @('tests/scripts/v1x/sub') }
    ) {
        Get-LocalCheckMissingFolder -Folders $Folder -Needed $Needed | Should-BeCollection $Missing
    }
}

Describe 'Get-LocalCheckPesterCommand' {
    It 'gives the child a command that parses, and an empty list for no exclusion, in a folder with <Name>' -ForEach @(
        @{ Name = 'an apostrophe'; Folder = "it's" }
        @{ Name = 'a curly apostrophe'; Folder = "it$([char]0x2019)s" }
    ) {
        $command = Get-LocalCheckPesterCommand -Version '1.0.0' -Paths (Join-Path $TestDrive $Folder)
        $problem = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($command, [ref]$null, [ref]$problem)
        $problem | Should-BeCollection -Count 0
        $isText = { param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] }
        $texts = $ast.FindAll($isText, $true)
        @($texts.Value) | Should-ContainCollection (Join-Path $TestDrive $Folder)
        $command | Should-BeLikeString '*$c.Run.ExcludePath = @();*'
    }

    It 'gives the child the exit code <Code> and the count for <Count> failed test(s)' -ForEach @(
        @{ Count = 0; Code = 0 }
        @{ Count = 1; Code = 1 }
        # As an exit code of its own this number is 0 on Linux and macOS
        @{ Count = 256; Code = 1 }
    ) {
        $folder = Join-Path $TestDrive "failed-$Count"
        $null = New-Item -ItemType Directory -Path $folder
        $failing = if ($Count -gt 0) { "It 'fails' -ForEach @(1..$Count) { throw ('x' + [char]10 + 'y') }" } else { '' }
        Set-Content -LiteralPath (Join-Path $folder 'a.Tests.ps1') -Value "Describe 'a' { It 'passes' { }; $failing }"
        $command = Get-LocalCheckPesterCommand -Version (Get-Module -Name Pester).Version -Paths $folder
        $output = @(& ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -Command $command)
        $LASTEXITCODE | Should-Be $Code
        @($output -like 'Pester result: *') | Should-BeCollection @("Pester result: 1 passed, $Count failed, 0 skipped")
        @($output -like 'Failed: *') | Should-BeCollection -Count ([System.Math]::Min($Count, 10))
        @($output -like 'Pester result: *') | Should-BeCollection @("Pester result: 1 passed, $Count failed, 0 skipped")
        $output[-1] -ceq 'Failed: a.fails - x' | Should-Be ($Count -gt 0)
    }

    It 'fails a test that uses an assertion of the old form, also where the assertion would pass' {
        $folder = Join-Path $TestDrive 'old-form'
        $null = New-Item -ItemType Directory -Path $folder
        Set-Content -LiteralPath (Join-Path $folder 'a.Tests.ps1') -Value "Describe 'a' { It 'old' { 1 | Should -Be 1 }; It 'new' { 1 | Should-Be 1 } }"
        $command = Get-LocalCheckPesterCommand -Version (Get-Module -Name Pester).Version -Paths $folder
        $output = @(& ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -Command $command)
        $LASTEXITCODE | Should-Be 1
        @($output -like 'Pester result: *') | Should-BeCollection @('Pester result: 1 passed, 1 failed, 0 skipped')
        $output[-1] | Should-BeLikeString 'Failed: a.old - *'
    }
}

Describe 'Invoke-PesterFile' {
    Context 'with files that pass and fail in every way' {
        BeforeAll {
            $root = Join-Path $TestDrive 'verdicts'
            $file = @{
                'skipped' = "Describe 'a' { It 'x' -Skip { } }"
                'inconclusive' = "Describe 'a' { It 'x' { Set-ItResult -Inconclusive -Because 'y' } }"
                'empty-list' = "Describe 'a' { It 'x' -ForEach @() -AllowNullOrEmptyForEach { } }"
                'no-test' = "Describe 'a' { }"
                'unparsed' = "Describe 'a' { It 'x' {"
                'no-result' = "Describe 'a' { It 'x' { [System.Environment]::Exit(0) } }"
            }
            foreach ($name in $file.Keys)
            {
                Set-RepositoryFile $root "$name.Tests.ps1" $file[$name]
            }
            $script:Result = @{}
            # test-graph: allow-data - The names of the files that the test writes.
            $path = @($file.Keys | ForEach-Object { "$_.Tests.ps1" })
            # A broken file of times, which may only cost the order
            $script:Times = Join-Path $TestDrive 'broken.json'
            Set-Content -LiteralPath $Times -Value '{ "skipped.Tests.ps1": '
            Set-RepositoryFile $root 'hanging.Tests.ps1' "Describe 'a' { It 'x' { Start-Sleep -Seconds 120 } }"
            @(
                Invoke-PesterFile -Root $root -Paths $path -ThrottleLimit 4 -TimesPath $Times
                # On its own, because the short limit would also end the other files on a busy computer
                Invoke-PesterFile -Root $root -Paths 'hanging.Tests.ps1' -TimeoutSeconds 5 -TimesPath $Times
            ) | ForEach-Object { $script:Result[($_.Name -replace '\.Tests\.ps1\z')] = $_ }
        }

        It 'returns one result for each file, also for more files than run at once and with a broken file of times' {
            $Result.Keys | Should-BeCollection -Count 7
        }

        It 'writes a broken file of times new' {
            (Get-Content -LiteralPath $Times -Raw | ConvertFrom-Json -AsHashtable).Keys | Should-BeCollection -Count 7
        }

        It 'passes the file <Name>, whose tests did not run for a reason that it states' -ForEach @(
            @{ Name = 'skipped'; Skipped = 1 }
            @{ Name = 'inconclusive'; Skipped = 1 }
            @{ Name = 'empty-list'; Skipped = 0 }
        ) {
            $Result[$Name].Problem | Should-BeEmptyString
            $Result[$Name].Count.Skipped | Should-Be $Skipped
            $Result[$Name].Failure | Should-BeCollection -Count 0
        }

        It 'fails the file <Name>' -ForEach @(
            @{ Name = 'no-test'; Problem = 'no test ran' }
            @{ Name = 'unparsed'; Problem = 'exit code 1' }
            @{ Name = 'no-result'; Problem = 'ended without a result, exit code 0' }
            @{ Name = 'hanging'; Problem = 'ran out of time after 5 seconds' }
        ) {
            $Result[$Name].Problem | Should-BeString $Problem
            $Result[$Name].Failure | Should-BeCollection @("Failed: $Name.Tests.ps1 - $Problem")
        }

        It 'kills the file that ran out of time and says so' {
            $Result['hanging'].TimedOut | Should-BeTrue
            $Result['hanging'].Seconds | Should-BeLessThan 60
            $Result['no-result'].TimedOut | Should-BeFalse
        }
    }

    Context 'with a file of times' {
        BeforeAll {
            function script:New-TimedRoot
            {
                [CmdletBinding()]
                [OutputType([string])]
                param([string]$Name)

                $root = Join-Path $TestDrive $Name
                $test = "Describe 'a' { It 'x' { } }"
                Set-RepositoryFile $root 'long.Tests.ps1' $test
                Set-RepositoryFile $root 'short.Tests.ps1' $test
                Set-RepositoryFile $root 'small.Tests.ps1' $test
                Set-RepositoryFile $root 'large.Tests.ps1' @($test, "# $('x' * 200)")

                return $root
            }
        }

        It 'starts the files without a time first, the larger before the smaller, then the longest, and keeps the times' {
            $root = New-TimedRoot 'ordered'
            Set-RepositoryFile $root 'other.Tests.ps1' 'not in this run'
            $times = Join-Path $TestDrive 'ordered.json'
            Set-Content -LiteralPath $times -Value '{ "short.Tests.ps1": 1, "long.Tests.ps1": 90.5, "other.Tests.ps1": 7, "gone.Tests.ps1": 8 }'
            $names = @(
                (Invoke-PesterFile -Root $root -Paths 'short.Tests.ps1', 'small.Tests.ps1', 'long.Tests.ps1',
                'large.Tests.ps1' -ThrottleLimit 1 -TimesPath $times).Name
            )
            $names | Should-BeCollection @('large.Tests.ps1', 'small.Tests.ps1', 'long.Tests.ps1', 'short.Tests.ps1')
            $written = Get-Content -LiteralPath $times -Raw | ConvertFrom-Json -AsHashtable
            @($written.Keys | Sort-Object) |
                Should-BeCollection @('large.Tests.ps1', 'long.Tests.ps1', 'other.Tests.ps1', 'short.Tests.ps1', 'small.Tests.ps1')
            $written['other.Tests.ps1'] | Should-Be 7
            $written['long.Tests.ps1'] | Should-BeLessThan 90
            Get-ChildItem -LiteralPath $TestDrive -Filter '*.tmp' | Should-BeCollection -Count 0
        }

        It 'reads no time from <Name>' -ForEach @(
            @{ Name = 'an empty file'; Text = '' }
            @{ Name = 'a list'; Text = '[1, 2]' }
            @{ Name = 'a time that is no number'; Text = '{ "a.Tests.ps1": "long" }' }
        ) {
            $times = Join-Path $TestDrive 'read.json'
            Set-Content -LiteralPath $times -Value $Text
            InModuleScope LocalCheckPester -Parameters @{ Times = $times } {
                (Read-PesterDuration -TimesPath $Times).Count | Should-Be 0
            }
        }

        It 'goes on without an error and leaves no file when the times cannot be written' {
            $folder = Join-Path $TestDrive 'unwritable'
            $times = Join-Path $folder 'times.json'
            $null = New-Item -ItemType Directory -Path $times
            InModuleScope LocalCheckPester -Parameters @{ Root = $folder; Times = $times } {
                $seconds = [System.Collections.Generic.Dictionary[string, double]]::new()
                Save-PesterDuration -Root $Root -TimesPath $Times -Duration $seconds
            }
            @(Get-ChildItem -LiteralPath $folder) | Should-BeCollection -Count 1
        }
    }
}

Describe 'Invoke-LocalCheckPester' {
    BeforeAll {
        Mock -ModuleName LocalCheckPester Install-PinnedModule { }
        $script:Run = New-Repository 'run' @{
            'tests/scripts/Good/good.Tests.ps1' = "Describe 'good' { It 'passes' { } }"
            'tests/scripts/Bad/bad.Tests.ps1' = "Describe 'bad' { It 'fails' { Write-Host 'said before'; throw 'it broke' } }"
            'tests/scripts/Docs/docs.Tests.ps1' = "Describe 'docs' { It 'fails' { throw 'left out' } }"
            'tests/scripts/DocsIndex/index.Tests.ps1' = "Describe 'index' { It 'passes' { } }"
        }
        $script:Log = New-LogFile
        $script:Step = Invoke-LocalCheckPester (New-TestContext -Root $Run) $Log @('tests/scripts') @('tests/scripts/Docs')
        $script:Text = @(Get-Content -LiteralPath $Log)
    }

    It 'fails the step for a file with a failed test' {
        $Step.Status | Should-BeString 'FAIL'
        $Step.Detail | Should-BeString '1 of 3 test files failed'
        $Step.FailedFile | Should-BeCollection @('tests/scripts/Bad/bad.Tests.ps1')
    }

    It 'writes a line for each file and the output of the failed one under its name' {
        @($Text -like 'PASS tests/scripts/Good/good.Tests.ps1: 1 passed, 0 failed, 0 skipped, * s') |
            Should-BeCollection -Count 1
        @($Text -like 'FAIL tests/scripts/Bad/bad.Tests.ps1: exit code 1, 0 passed, 1 failed, 0 skipped, * s') |
            Should-BeCollection -Count 1
        $head = [array]::IndexOf($Text, '==> Output of tests/scripts/Bad/bad.Tests.ps1')
        $head | Should-BeGreaterThan -1
        ($Text[$head..($Text.Count - 1)] -join "`n") | Should-BeLikeString '*said before*'
    }

    It 'ends the log with the total and the names of the failed tests' {
        $Text[-2] | Should-BeString '2 tests passed, 1 failed and 0 skipped. 2 of 3 test files passed.'
        $Text[-1] | Should-BeString 'Failed: bad.fails - it broke'
    }

    It 'runs no file below a folder of ExcludePath, and takes it as a folder' {
        @($Text -like '*docs.Tests.ps1*') | Should-BeCollection -Count 0
        @($Text -like 'PASS tests/scripts/DocsIndex/index.Tests.ps1:*') | Should-BeCollection -Count 1
    }

    It 'keeps the times in the Git directory of the repository' {
        $times = Get-Content -LiteralPath (Join-Path $Run '.git/local-check/times/pester.json') -Raw |
            ConvertFrom-Json -AsHashtable
        $times.Keys | Should-BeCollection -Count 3
    }

    It 'passes with the number of tests and files' {
        $result = Invoke-LocalCheckPester (New-TestContext -Root $Run) (New-LogFile) @('tests/scripts/Good')
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeLikeString 'Pester *, 1 tests passed in 1 files'
    }

    It 'fails when a file leaves no result' {
        Mock -ModuleName LocalCheckPester Invoke-PesterFile {
            [pscustomobject]@{ Name = 'a'; Line = @(); Count = $null; Seconds = 0; Problem = ''; Failure = @() }
        }
        $result = Invoke-LocalCheckPester (New-TestContext -Root $Run) (New-LogFile) @('tests/scripts')
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString '1 of 4 test files left a result'
        $result.FailedFile | Should-BeNull
    }

    It 'fails for folders without a test file' {
        $result = Invoke-LocalCheckPester (New-TestContext -Root $Run) (New-LogFile) @('tests/scripts/Good') @('tests/scripts/Good')
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'no test file'
    }

    It 'passes without a folder and starts no Pester' {
        Mock -ModuleName LocalCheckPester Invoke-PesterFile { }
        $result = Invoke-LocalCheckPester (New-TestContext -Root $Run) (New-LogFile) @()
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString 'no test'
        Should-NotInvoke Invoke-PesterFile -ModuleName LocalCheckPester
    }
}
