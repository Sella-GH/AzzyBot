#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckPester', 'LocalCheckTools', 'PinnedModule'
    $script:Command = Join-Path $script:Scripts 'Invoke-ScriptTest.ps1'

    $script:PinPaths = InModuleScope LocalCheckTools { $script:GeneralPinPath, $script:ProjectPinPath }
    $project = Join-Path $TestDrive 'tool-pins-project.json'
    Set-Content -Path $project -Value '{ "own": { "version": "1.0.0", "repository": "example/own", "tag": "v{0}", "archives": { } } }'
    # A copy, so that only the profile of this test stands beside it
    $general = Join-Path $TestDrive 'tool-pins.json'
    Copy-Item -LiteralPath $script:PinPaths[0] -Destination $general
    Set-Content -Path (Join-Path $TestDrive 'tool-pins-sample.json') -Value '{ "extra": { "version": "1.0.0", "repository": "example/extra", "tag": "v{0}", "archives": { } } }'
    InModuleScope LocalCheckTools -Parameters @{ GeneralPath = $general; ProjectPath = $project } {
        $script:GeneralPinPath, $script:ProjectPinPath = $GeneralPath, $ProjectPath
    }

    # A folder of test files, one for each name, with the given examples
    function script:New-TestFolder
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([hashtable]$File)

        $folder = Join-Path $TestDrive "tests $([guid]::NewGuid().ToString('N').Substring(0, 8))"
        $null = New-Item -ItemType Directory -Path $folder
        foreach ($name in $File.Keys)
        {
            # test-graph: allow-data - The test files of a case are in the test drive.
            Set-Content -LiteralPath (Join-Path $folder "$name.Tests.ps1") -Value "Describe '$name' { $($File[$name]) }"
        }

        return $folder
    }

    function script:Invoke-Script
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string[]]$Folders, [switch]$OldestPowerShell)

        $output = @(
            & $script:Command -Folders $Folders -ThrottleLimit 2 -OldestPowerShell:$OldestPowerShell 6>&1 |
                ForEach-Object { "$_" }
        )

        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Line = $output }
    }
}

AfterAll {
    # A later test file of the same session may reuse this module
    InModuleScope LocalCheckTools -Parameters @{ Paths = $script:PinPaths } {
        $script:GeneralPinPath, $script:ProjectPinPath = $Paths
    }
}

Describe 'Invoke-ScriptTest.ps1' {
    BeforeEach {
        Mock Install-PinnedModule { }
        Mock Install-PinnedTool { }
    }

    It 'installs the modules and the downloaded tools of the general pins and of a profile, and runs every file of the folders' {
        $first = New-TestFolder @{ A = "It 'passes' { }" }
        $second = New-TestFolder @{ B = "It 'passes' { }; It 'waits' -Skip { }" }

        $run = Invoke-Script "$first,$second"

        $run.ExitCode | Should-Be 0
        $run.Line | Should-BeCollection @('2 tests passed, 0 failed and 1 skipped. 2 of 2 test files passed.')
        Should-Invoke Install-PinnedModule -Times 1 -Exactly -ParameterFilter { $Name -eq 'Pester' }
        Should-Invoke Install-PinnedModule -Times 1 -Exactly -ParameterFilter { $Name -eq 'PSScriptAnalyzer' }
        Should-Invoke Install-PinnedTool -Times 6 -Exactly
        foreach ($tool in 'actionlint', 'extra', 'gitleaks', 'shellcheck', 'shfmt', 'zizmor')
        {
            Should-Invoke Install-PinnedTool -Times 1 -Exactly -ParameterFilter { $Name -eq $tool }
        }
    }

    It 'runs the files with the pinned oldest PowerShell, also where a test starts pwsh by its name' {
        $path = $env:PATH
        Mock Install-PinnedTool { Join-Path $TestDrive 'oldest/pwsh' } -ParameterFilter { $Name -eq 'oldest-powershell' }
        # The filter is read at the call, while the search path is the one of the script
        Mock Invoke-PesterFile {
            [pscustomobject]@{
                Name = 'a'
                Line = @()
                Count = [pscustomobject]@{ Passed = 1; Failed = 0; Skipped = 0 }
                Problem = ''
                Failure = [string[]]@()
            }
        } -ParameterFilter {
            $PowerShellPath -ceq (Join-Path $TestDrive 'oldest/pwsh') -and
            $env:PATH.Split([System.IO.Path]::PathSeparator)[0] -ceq (Split-Path -Parent $PowerShellPath)
        }
        try
        {
            $run = Invoke-Script (New-TestFolder @{ A = "It 'passes' { }" }) -OldestPowerShell
        }
        finally
        {
            $env:PATH = $path
        }

        $version = (Get-ToolPin -Name 'oldest-powershell').version
        $run.Line | Should-BeCollection @("The tests run with PowerShell $version.", '1 tests passed, 0 failed and 0 skipped. 1 of 1 test files passed.')
        $run.ExitCode | Should-Be 0
    }

    It 'prints the output of a failed file alone and names its failed test last' {
        $folder = New-TestFolder @{ Good = "It 'passes' { }"; Bad = "It 'breaks' { throw 'it is broken' }" }

        $run = Invoke-Script $folder

        $run.ExitCode | Should-Be 1
        @($run.Line -like '==> *') | Should-BeCollection -Count 1
        $run.Line[0] | Should-BeLikeString '==> *Bad.Tests.ps1 failed: exit code 1'
        $run.Line -join "`n" | Should-NotMatchString 'Good'
        $run.Line[-2] | Should-BeString '1 tests passed, 1 failed and 0 skipped. 1 of 2 test files passed.'
        $run.Line[-1] | Should-BeString 'Failed: Bad.breaks - it is broken'
    }

    It 'names ten failed tests at most' {
        $six = "It 'breaks <_>' -ForEach @(1..6) { throw 'no' }"
        $run = Invoke-Script (New-TestFolder @{ A = $six; B = $six })

        $total = [array]::FindIndex([string[]]$run.Line, [Predicate[string]] { param($line) $line -like '0 tests passed*' })
        $last = $run.Line[($total + 1)..($run.Line.Count - 1)]
        $last | Should-BeCollection -Count 10
        @($last -like 'Failed: *') | Should-BeCollection -Count 10
    }

    It 'fails a file that <Case>' -ForEach @(
        @{
            Case = 'ends without a result'
            Text = "BeforeAll { [System.Environment]::Exit(0) }; It 'passes' { }"
            Message = 'Failed: *Gone.Tests.ps1 - ended without a result, exit code 0'
        }
        @{ Case = 'runs no test'; Text = ''; Message = 'Failed: *Gone.Tests.ps1 - no test ran' }
        @{ Case = 'fails without a failed test'; Text = "AfterAll { throw 'late' }; It 'passes' { }"; Message = 'Failed: *' }
    ) {
        $run = Invoke-Script (New-TestFolder @{ Gone = $Text })

        $run.ExitCode | Should-Be 1
        $run.Line[-1] | Should-BeLikeString $Message
    }

    It 'fails when there is no test file' {
        $run = Invoke-Script (New-TestFolder @{})

        $run.ExitCode | Should-Be 1
        $run.Line[-1] | Should-BeLikeString 'Failed: no test file in *'
    }

    It 'ends with the exit code <Code> and runs no test when an install throws a <Type>' -ForEach @(
        @{ Type = 'System.Net.WebException'; Code = 3; Line = 'Download failed: it broke here' }
        @{ Type = 'System.InvalidOperationException'; Code = 1; Line = "Failed: it broke`nhere" }
    ) {
        Mock Install-PinnedTool { throw ($Type -as [type])::new("it broke`nhere") }

        $run = Invoke-Script (New-TestFolder @{ A = "It 'passes' { }" })

        $run.ExitCode | Should-Be $Code
        $run.Line | Should-BeCollection @($Line)
    }
}
