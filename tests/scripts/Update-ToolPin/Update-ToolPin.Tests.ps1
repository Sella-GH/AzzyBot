#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckStorage', 'LocalCheckTools', 'ToolPin'
    $script:Command = Join-Path $script:Scripts 'Update-ToolPin.ps1'
    $script:Pinned = (Get-ToolPin -Name 'gitleaks').version

    $script:PinPaths = InModuleScope LocalCheckTools { $script:GeneralPinPath, $script:ProjectPinPath }
    # A copy, because the pin files of the profiles stand beside the real one and differ between repositories
    $general = Join-Path $TestDrive 'tool-pins.json'
    Copy-Item -LiteralPath (Join-Path $script:Scripts 'tool-pins.json') -Destination $general
    Set-Content -Path (Join-Path $TestDrive 'tool-pins-sample.json') -Value '{ "theirs": { "version": "1.0.0", "repository": "example/theirs", "tag": "v{0}" } }'
    $project = Join-Path $TestDrive 'tool-pins-project.json'
    Set-Content -Path $project -Value '{ "own": { "version": "1.0.0", "repository": "example/own", "tag": "v{0}" }, "server": { "version": "3.0.0", "image": "example/server" } }'
    InModuleScope LocalCheckTools -Parameters @{ GeneralPath = $general; ProjectPath = $project } {
        $script:GeneralPinPath = $GeneralPath
        $script:ProjectPinPath = $ProjectPath
    }
}

AfterAll {
    # A later test file of the same session may reuse this module
    InModuleScope LocalCheckTools -Parameters @{ Paths = $script:PinPaths } {
        $script:GeneralPinPath, $script:ProjectPinPath = $Paths
    }
}

Describe 'Update-ToolPin.ps1' {
    BeforeEach {
        Mock Initialize-LocalCheckWorkDirectory { Join-Path $TestDrive 'work' }
        Mock Set-ToolPin {}
        Mock Get-ToolPinTarget { if ($Tool -eq 'server') { throw 'names no repository' }; '99.0.0' }
    }

    It 'lists with -Check the outdated pins, marks the general ones, names those that it cannot check and writes nothing' {
        Mock Get-OutdatedToolPin {
            [pscustomobject]@{
                Tool = 'gitleaks'
                Pinned = '1.0.0'
                Target = '1.1.0'
                Uri = 'https://example.test/v1.1.0'
                Shared = $true
            }
            [pscustomobject]@{
                Tool = 'own'
                Pinned = '1.0.0'
                Target = '2.0.0'
                Uri = 'https://example.test/v2.0.0'
                Shared = $false
            }
        }
        $output = @(& $script:Command -Check 6>&1 | ForEach-Object { "$_" })
        $LASTEXITCODE | Should-Be 0
        $output[0] | Should-BeLikeString 'gitleaks (general): 1.0.0*1.1.0*https://example.test/v1.1.0*'
        $output[1] | Should-BeLikeString 'own: 1.0.0*2.0.0*'
        $output[2] | Should-BeLikeString 'script-test-image (general): *is pinned, not checked*'
        $output[3] | Should-BeLikeString 'server: 3.0.0 is pinned, not checked*'
        $output[4] | Should-BeLikeString '2 of 10 checked pins out of date.'
        $output.Count | Should-Be 5
        Should-NotInvoke Set-ToolPin
    }

    It 'fails with -Check when a release cannot be read' {
        Mock Get-OutdatedToolPin { throw 'offline' }
        & $script:Command -Check 6> $null
        $LASTEXITCODE | Should-Be 1
    }

    It 'moves a pin of the project to the target without -Version and removes its work folder' {
        Mock Set-ToolPin { Test-Path $DownloadDirectory | Should-BeTrue }
        & $script:Command -Tool 'OWN' 6> $null
        $LASTEXITCODE | Should-Be 0
        Should-Invoke Set-ToolPin -Times 1 -Exactly -ParameterFilter { $Tool -ceq 'own' -and $Version -eq '99.0.0' }
        Get-ChildItem (Join-Path $TestDrive 'work') | Should-BeCollection @()
    }

    It 'writes no pin for a target that is not of the form 1.2.3' {
        Mock Get-ToolPinTarget { '99.0' }
        $output = @(& $script:Command -Tool 'own' 6>&1 | ForEach-Object { "$_" })
        $LASTEXITCODE | Should-Be 1
        $output | Should-BeLikeString "Failed: The newest release of own has the version '99.0'*"
        Should-NotInvoke Set-ToolPin
    }

    It 'refuses a general pin without -General and says so' {
        $output = @(& $script:Command -Tool 'gitleaks' -Version '9.8.7' 6>&1 | ForEach-Object { "$_" })
        $LASTEXITCODE | Should-Be 1
        $output | Should-BeLikeString 'Failed: the pin of gitleaks is in scripts/tool-pins.json. It moves only with -General.'
        Should-NotInvoke Set-ToolPin
        Should-NotInvoke Get-ToolPinTarget
    }

    It 'refuses the pin of a profile without -General and names its file' {
        $output = @(& $script:Command -Tool 'theirs' 6>&1 | ForEach-Object { "$_" })
        $LASTEXITCODE | Should-Be 1
        $output | Should-BeLikeString 'Failed: the pin of theirs is in scripts/tool-pins-sample.json. It moves only with -General.'
        Should-NotInvoke Set-ToolPin
    }

    It 'moves a general pin with -General' {
        & $script:Command -Tool 'GitLeaks' -General 6> $null
        $LASTEXITCODE | Should-Be 0
        Should-Invoke Set-ToolPin -Times 1 -Exactly -ParameterFilter { $Tool -ceq 'gitleaks' -and $Version -eq '99.0.0' }
    }

    It 'does nothing without -Version when the pin has the target version' {
        Mock Get-ToolPinTarget { $script:Pinned }
        & $script:Command -Tool 'gitleaks' -General 6> $null
        $LASTEXITCODE | Should-Be 0
        Should-NotInvoke Set-ToolPin
    }

    It 'takes the given version without a look at the newest one, also when it is pinned' {
        & $script:Command -Tool 'gitleaks' -Version $script:Pinned -General 6> $null
        $LASTEXITCODE | Should-Be 0
        Should-Invoke Set-ToolPin -Times 1 -Exactly -ParameterFilter { $Version -eq $script:Pinned }
        Should-NotInvoke Get-ToolPinTarget
    }

    It 'exits with 1 and removes its work folder when the pin cannot be written' {
        Mock Set-ToolPin { throw 'mismatch' }
        & $script:Command -Tool 'own' 6> $null
        $LASTEXITCODE | Should-Be 1
        Get-ChildItem (Join-Path $TestDrive 'work') | Should-BeCollection @()
    }

    It 'exits with 1 for a tool without a pin' {
        & $script:Command -Tool 'other' 6> $null
        $LASTEXITCODE | Should-Be 1
        Should-NotInvoke Set-ToolPin
    }

    It 'exits with 1 for a pin without repository' {
        $output = @(& $script:Command -Tool 'server' 6>&1 | ForEach-Object { "$_" })
        $LASTEXITCODE | Should-Be 1
        $output | Should-BeLikeString 'Failed: names no repository'
        Should-NotInvoke Set-ToolPin
    }

    It 'refuses the version <Version>, which is not three numbers' -ForEach @(
        @{ Version = 'v1.2.3' }
        @{ Version = '1.2' }
        @{ Version = '' }
    ) {
        $output = @(& $script:Command -Tool 'own' -Version $Version 6>&1 | ForEach-Object { "$_" })
        $LASTEXITCODE | Should-Be 1
        $output | Should-BeString "Failed: -Version takes a version such as 1.2.3, not '$Version'." -CaseSensitive
        Should-NotInvoke Set-ToolPin
    }

    It 'refuses -Check together with -Tool' {
        { & $script:Command -Check -Tool 'gitleaks' } | Should-Throw -FullyQualifiedErrorId 'AmbiguousParameterSet,Update-ToolPin.ps1'
    }
}
