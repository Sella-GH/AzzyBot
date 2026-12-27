#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckTools'
    $script:SavedRoot = $env:LOCAL_CHECK_ROOT
    # A copy, because the pin files of the profiles stand beside the real one and differ between repositories
    $script:GeneralFile = Join-Path $TestDrive 'tool-pins.json'
    Copy-Item -LiteralPath (Join-Path $script:Scripts 'tool-pins.json') -Destination $script:GeneralFile
    $script:PinPaths = InModuleScope LocalCheckTools { $script:GeneralPinPath, $script:ProjectPinPath }

    # The pin files that the module reads, $null for the copy of the general file of the repository
    function script:Set-PinFile
    {
        [CmdletBinding()]
        param([string]$General, [string]$Project)

        if (-not $General) { $General = $script:GeneralFile }
        if (-not $Project) { $Project = Join-Path $TestDrive 'no-project-pins.json' }
        InModuleScope LocalCheckTools -Parameters @{ GeneralPath = $General; ProjectPath = $Project } {
            $script:GeneralPinPath = $GeneralPath
            $script:ProjectPinPath = $ProjectPath
        }
    }

    function script:New-PinFile
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Name, [hashtable]$Pins)

        # test-graph: allow-data - The helper writes the file into the folder of the test.
        $path = Join-Path $TestDrive "$Name-$([guid]::NewGuid().ToString('N').Substring(0, 8)).json"
        Set-Content -Path $path -Value ($Pins | ConvertTo-Json -Depth 10)

        return $path
    }
}

AfterAll {
    $env:LOCAL_CHECK_ROOT = $script:SavedRoot
    # A later test file of the same session may reuse this module
    InModuleScope LocalCheckTools -Parameters @{ Paths = $script:PinPaths } {
        $script:GeneralPinPath, $script:ProjectPinPath = $Paths
    }
}

Describe 'Get-ToolPin' {
    BeforeAll {
        Set-PinFile
    }

    It 'pins <Tool> in the general file' -ForEach @(
        @{ Tool = 'actionlint' }
        @{ Tool = 'gitleaks' }
        @{ Tool = 'pester' }
        @{ Tool = 'psscriptanalyzer' }
        @{ Tool = 'shellcheck' }
        @{ Tool = 'shfmt' }
    ) {
        (Get-ToolPin -Name $Tool).version | Should-MatchString '^\d+\.\d+\.\d+$'
        (Get-ToolPin -Name $Tool).repository | Should-MatchString '^[^/]+/[^/]+$'
    }

    It 'pins the image of the script tests by the digest of all its architectures' {
        $pin = Get-ToolPin -Name 'script-test-image'
        $pin.version | Should-MatchString '^\d+\.\d+\.\d+-[a-z]+$'
        $pin.image | Should-MatchString '^[a-z0-9./-]+@sha256:[0-9a-f]{64}$'
    }

    It 'gives <Tool> a SHA-256 for each platform' -ForEach @(
        @{ Tool = 'actionlint' }
        @{ Tool = 'gitleaks' }
        @{ Tool = 'shellcheck' }
        @{ Tool = 'shfmt' }
    ) {
        $archives = (Get-ToolPin -Name $Tool).archives.PSObject.Properties
        @($archives.Name | Sort-Object) |
            Should-BeCollection @('linux-arm64', 'linux-x64', 'osx-arm64', 'osx-x64', 'win-arm64', 'win-x64')
        $archives.Value | ForEach-Object { $_.sha256 | Should-MatchString '^[0-9a-f]{64}$' }
    }

    It 'finds a tool whatever the case of its name' {
        (Get-ToolPin -Name 'PSScriptAnalyzer').version | Should-BeString (Get-ToolPin -Name 'psscriptanalyzer').version
    }

    It 'refuses a name that is no pinned tool and lists the names' {
        { Get-ToolPin -Name 'other' } | Should-Throw -FullyQualifiedErrorId 'ToolUnknown' -ExceptionMessage '*actionlint, gitleaks*'
    }
}

Describe 'The pins of a project' {
    It 'adds its tools to the general ones and returns their other keys as they are' {
        Set-PinFile -Project (New-PinFile 'project' @{ '$comment' = 'x'; mine = @{ version = '1.0.0'; image = 'example/mine' } })
        $names = @(Get-ToolPinName)
        $names |
            Should-BeCollection @(
                'actionlint', 'gitleaks', 'mine', 'oldest-powershell', 'pester', 'psscriptanalyzer',
                'script-test-image', 'shellcheck', 'shfmt', 'zizmor'
            )
        (Get-ToolPin -Name 'mine').image | Should-BeString 'example/mine'
        (Get-ToolPinLocation -Name 'MINE').Name | Should-BeString 'mine' -CaseSensitive
        (Get-ToolPinLocation -Name 'mine').Shared | Should-BeFalse
        (Get-ToolPinLocation -Name 'gitleaks').Shared | Should-BeTrue
    }

    It 'refuses a tool that both files pin and names it' {
        Set-PinFile -Project (New-PinFile 'project' @{ GitLeaks = @{ version = '1.0.0' } })
        { Get-ToolPinName } | Should-Throw -FullyQualifiedErrorId 'ToolPinDuplicate' -ExceptionMessage '*GitLeaks is pinned in both*'
        { Get-ToolPin -Name 'pester' } | Should-Throw -FullyQualifiedErrorId 'ToolPinDuplicate'
    }
}

Describe 'The pins of a profile' {
    BeforeAll {
        $script:Folder = Join-Path $TestDrive 'profile'
        $null = New-Item -ItemType Directory -Path $script:Folder
        Copy-Item -LiteralPath $script:GeneralFile -Destination $script:Folder
        $script:ProfileFile = Join-Path $script:Folder 'tool-pins-sample.json'
        $script:ProjectFile = Join-Path $script:Folder 'tool-pins-project.json'
    }

    BeforeEach {
        Set-Content -LiteralPath $script:ProfileFile -Value '{ "$comment": "x", "theirs": { "version": "1.0.0", "image": "example/theirs" } }'
        Set-Content -LiteralPath $script:ProjectFile -Value '{ "mine": { "version": "2.0.0", "image": "example/mine" } }'
        Set-PinFile -General (Join-Path $script:Folder 'tool-pins.json') -Project $script:ProjectFile
    }

    It 'stand beside the general ones and are shared, but not general' {
        @(Get-ToolPinName) | Should-ContainCollection @('mine')
        $location = Get-ToolPinLocation -Name 'theirs'
        $location.Path | Should-BeString $script:ProfileFile
        $location.Shared | Should-BeTrue
    }

    It 'refuses a tool that the project pins too and names both files' {
        Set-Content -LiteralPath $script:ProjectFile -Value '{ "theirs": { "version": "2.0.0" } }'
        { Get-ToolPinName } |
            Should-Throw -FullyQualifiedErrorId 'ToolPinDuplicate' -ExceptionMessage '*theirs is pinned in both tool-pins-sample.json and tool-pins-project.json*'
    }
}

Describe 'Get-ToolArchive' {
    BeforeAll {
        Set-PinFile
    }

    It 'puts the version into the tag and the name of the archive' {
        $archive = Get-ToolArchive -Tool 'gitleaks' -Version '1.2.3' | Where-Object { $_.Platform -eq 'linux-x64' }
        $archive.Name | Should-BeString 'gitleaks_1.2.3_linux_x64.tar.gz'
        $archive.Uri | Should-BeString 'https://github.com/gitleaks/gitleaks/releases/download/v1.2.3/gitleaks_1.2.3_linux_x64.tar.gz'
    }

    It 'takes the server of the publisher where the pin names one' {
        Set-PinFile -Project (New-PinFile 'project' @{
                mine = @{
                    version = '1.0.0'; repository = 'example/mine'; tag = 'v{0}'; download = 'https://example.test/dist/v{0}'
                    archives = @{ 'win-x64' = @{ name = 'win-x64/mine.exe' } }
                }
            })
        (Get-ToolArchive -Tool 'mine' -Version '1.2.3').Uri | Should-BeString 'https://example.test/dist/v1.2.3/win-x64/mine.exe'
        Set-PinFile
    }

    It 'gives none for a PowerShell module' {
        Get-ToolArchive -Tool 'pester' -Version '1.2.3' | Should-BeCollection @()
    }
}

Describe 'Get-ModulePackageUri' {
    It 'names the package of the version in the PowerShell Gallery' {
        Get-ModulePackageUri -Name 'Example.Module' -Version '1.2.3' |
            Should-BeString 'https://www.powershellgallery.com/api/v2/package/Example.Module/1.2.3' -CaseSensitive
    }
}

Describe 'Get-ToolPlatform' {
    It 'names the operating system and the architecture of this machine' {
        Get-ToolPlatform | Should-MatchString '^(win|linux|osx)-(x64|arm64)$'
    }
}

Describe 'Install-PinnedTool with a tool on PATH' {
    BeforeAll {
        Set-PinFile
    }

    BeforeEach {
        $script:Fake = Join-Path $TestDrive 'fake-tool.ps1'
        $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive "root-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        Mock -ModuleName LocalCheckTools Get-Command { [pscustomobject]@{ Source = $script:Fake } } -ParameterFilter {
            $Name -eq 'shellcheck' -or $Name -eq 'gitleaks'
        }
        Mock -ModuleName LocalCheckTools Install-PinnedArchive { 'the-download' }
    }

    It 'takes it when a line of its version output is the pinned one' {
        Set-Content $script:Fake "Write-Output 'ShellCheck - shell script analysis tool' 'version: $((Get-ToolPin -Name 'shellcheck').version)' 'license: GNU General Public License, version 3'"
        Install-PinnedTool -Name 'shellcheck' | Should-BeString $script:Fake
        Set-Content $script:Fake "Write-Output 'v$((Get-ToolPin -Name 'gitleaks').version)'"
        Install-PinnedTool -Name 'gitleaks' | Should-BeString $script:Fake
    }

    It 'leaves it alone when its version is <Case>' -ForEach @(
        @{ Case = 'another one'; Suffix = $null }
        @{ Case = 'the pinned one with more digits'; Suffix = '1' }
    ) {
        $version = if ($Suffix) { "$((Get-ToolPin -Name 'shellcheck').version)$Suffix" } else { '0.1.0' }
        Set-Content $script:Fake "Write-Output 'version: $version'"
        Install-PinnedTool -Name 'shellcheck' | Should-BeString 'the-download'
    }

    It 'leaves a program alone that fails to name its version' {
        if ($IsWindows)
        {
            $script:Fake = Join-Path $TestDrive 'failing-tool.cmd'
            Set-Content -LiteralPath $script:Fake -Value '@exit /b 1'
        }
        else
        {
            $script:Fake = Join-Path $TestDrive 'failing-tool'
            [System.IO.File]::WriteAllText($script:Fake, "#!/bin/sh`nexit 1`n")
            chmod +x $script:Fake
        }

        Install-PinnedTool -Name 'shellcheck' | Should-BeString 'the-download'
    }
}

Describe 'Install-PinnedTool with a pin that PATH does not satisfy' {
    It 'never looks for the program there and needs no version arguments' {
        Set-PinFile -Project (New-PinFile 'project' @{
                mine = @{
                    version = '1.0.0'; repository = 'example/mine'; tag = 'v{0}'; onPath = $false
                    archives = @{ 'linux-x64' = @{ name = 'mine.tgz'; member = 'package/index.js'; sha256 = '0' * 64 } }
                }
            })
        $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive "root-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        Mock -ModuleName LocalCheckTools Get-ToolPlatform { 'linux-x64' }
        Mock -ModuleName LocalCheckTools Get-Command { throw 'PATH was searched' } -ParameterFilter { $Name -eq 'mine' }
        Mock -ModuleName LocalCheckTools Install-PinnedArchive { 'the-download' }

        Install-PinnedTool -Name 'mine' | Should-BeString 'the-download'
    }
}

Describe 'Install-PinnedTool with a function of the name of the tool' {
    It 'looks past it' {
        Set-PinFile
        $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive "root-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        Mock -ModuleName LocalCheckTools Install-PinnedArchive { 'the-download' }
        $savedPath = $env:PATH
        $env:PATH = $TestDrive
        ${function:global:shellcheck} = { 'a function' }
        try
        {
            Install-PinnedTool -Name 'shellcheck' | Should-BeString 'the-download'
        }
        finally
        {
            Remove-Item -Path 'function:shellcheck'
            $env:PATH = $savedPath
        }
    }
}

Describe 'Install-PinnedTool without the tool on PATH' {
    BeforeAll {
        Set-PinFile
    }

    BeforeEach {
        $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive "root-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        Mock -ModuleName LocalCheckTools Get-Command { $null } -ParameterFilter { $Name -in 'gitleaks', 'shellcheck', 'shfmt' }
    }

    It 'takes <Executable> of <Tool> on <Platform>' -ForEach @(
        @{ Tool = 'gitleaks'; Platform = 'win-x64'; Executable = 'gitleaks.exe' }
        @{ Tool = 'gitleaks'; Platform = 'linux-x64'; Executable = 'gitleaks' }
        @{ Tool = 'shellcheck'; Platform = 'win-arm64'; Executable = 'shellcheck.exe' }
        @{ Tool = 'shellcheck'; Platform = 'osx-arm64'; Executable = 'shellcheck-v{0}/shellcheck' }
        @{ Tool = 'shfmt'; Platform = 'win-arm64'; Executable = 'shfmt.exe' }
        @{ Tool = 'shfmt'; Platform = 'linux-arm64'; Executable = 'shfmt' }
    ) {
        $target = $Platform
        Mock -ModuleName LocalCheckTools Get-ToolPlatform { $target }
        Mock -ModuleName LocalCheckTools Install-PinnedArchive { 'the-download' }
        Install-PinnedTool -Name $Tool | Should-BeString 'the-download'
        $expected = $Executable -f (Get-ToolPin -Name $Tool).version
        Should-Invoke Install-PinnedArchive -ModuleName LocalCheckTools -Times 1 -Exactly -ParameterFilter {
            $Executable -eq $expected -and -not $WholeArchive
        }
    }

    It 'fails with a NotSupportedException on the platform <Case>' -ForEach @(
        @{ Case = 'that no pin covers'; Platform = $null }
        @{ Case = 'without an archive'; Platform = 'linux-riscv64' }
    ) {
        $target = $Platform
        Mock -ModuleName LocalCheckTools Get-ToolPlatform { $target }
        { Install-PinnedTool -Name 'gitleaks' } |
            Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage 'no pinned download for this platform. *'
    }

    It 'reports a failed download as a WebException' {
        Mock -ModuleName PinnedArchive Invoke-WebRequest { throw 'offline' }
        { Install-PinnedTool -Name 'gitleaks' } |
            Should-Throw -ExceptionType ([System.Net.WebException]) -ExceptionMessage 'download of gitleaks * failed: offline'
        Get-ChildItem (Join-Path $env:LOCAL_CHECK_ROOT 'work') | Should-BeCollection @()
    }

    It 'refuses an archive whose checksum differs from the pin, and leaves no cache and no download' {
        Mock -ModuleName PinnedArchive Invoke-WebRequest { Set-Content -Path $OutFile -Value 'not an archive' }
        { Install-PinnedTool -Name 'gitleaks' } | Should-Throw -FullyQualifiedErrorId 'ChecksumMismatch'
        Test-Path (Join-Path $env:LOCAL_CHECK_ROOT 'tools') | Should-BeFalse
        Get-ChildItem (Join-Path $env:LOCAL_CHECK_ROOT 'work') | Should-BeCollection @()
    }

    It 'refuses a tool that names no program to run' {
        { Install-PinnedTool -Name 'pester' } | Should-Throw -ExceptionMessage '*names no program to run'
    }
}

Describe 'Install-PinnedTool with a pin of a project' {
    BeforeAll {
        $tar = if ($IsWindows) { Join-Path $env:SystemRoot 'System32/tar.exe' } else { 'tar' }
        $source = Join-Path $TestDrive 'archive-source'
        $null = New-Item -ItemType Directory -Path (Join-Path $source 'bundle') -Force
        Set-Content -Path (Join-Path $source 'bundle/mine') -Value 'tool'
        Set-Content -Path (Join-Path $source 'bundle/library') -Value 'library'
        $script:Archive = Join-Path $TestDrive 'mine.tar.gz'
        & $tar -czf $script:Archive -C $source bundle
        $hash = (Get-FileHash -Algorithm SHA256 -Path $script:Archive).Hash.ToLowerInvariant()
        Set-PinFile -Project (New-PinFile 'project' @{
                mine = @{
                    version          = '2.0.0'
                    repository       = 'example/mine'
                    tag              = 'v{0}'
                    versionArguments = @('--version')
                    versionPattern   = '^{0}$'
                    wholeArchive     = $true
                    archives         = @{
                        'linux-x64' = @{ name = 'mine-{0}.tar.gz'; member = 'bundle/mine'; sha256 = $hash }
                    }
                }
            })
    }

    It 'downloads the archive of the release and unpacks everything into the cache' {
        $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive 'root-mine'
        Mock -ModuleName LocalCheckTools Get-Command { $null } -ParameterFilter { $Name -eq 'mine' }
        Mock -ModuleName LocalCheckTools Get-ToolPlatform { 'linux-x64' }
        Mock -ModuleName PinnedArchive Invoke-WebRequest { Copy-Item -Path $script:Archive -Destination $OutFile }

        $folder = Join-Path $env:LOCAL_CHECK_ROOT "tools/mine/2.0.0-$((Get-FileHash -Algorithm SHA256 -Path $script:Archive).Hash.Substring(0, 16).ToLowerInvariant())"
        Install-PinnedTool -Name 'MINE' | Should-BeString (Join-Path $folder 'bundle/mine')

        Test-Path (Join-Path $folder 'bundle/library') | Should-BeTrue
        Should-Invoke Invoke-WebRequest -ModuleName PinnedArchive -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://github.com/example/mine/releases/download/v2.0.0/mine-2.0.0.tar.gz' }
    }
}
