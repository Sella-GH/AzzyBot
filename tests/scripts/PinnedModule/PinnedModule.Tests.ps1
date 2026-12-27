#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PinnedArchive', 'LocalCheckTools', 'PinnedModule'
    $script:PinPaths = InModuleScope LocalCheckTools { $script:GeneralPinPath, $script:ProjectPinPath }
    $script:ModulePath = $env:PSModulePath

    # A package as the Gallery has it: the files of the module and what the package format adds.
    # The brackets of one name are a pattern for -Path, so the files are written through the runtime
    $source = Join-Path $TestDrive 'package-source'
    foreach ($file in 'en-US/about_Example.help.txt', '_rels/.rels', 'package/services/metadata/core.psmdcp',
        '[Content_Types].xml', 'Example.Module.nuspec')
    {
        $path = Join-Path $source $file
        $null = [System.IO.Directory]::CreateDirectory((Split-Path -Parent $path))
        [System.IO.File]::WriteAllText($path, $file)
    }
    [System.IO.File]::WriteAllText((Join-Path $source 'Example.Module.psm1'), '')
    [System.IO.File]::WriteAllText((Join-Path $source 'Example.Module.psd1'), "@{ ModuleVersion = '1.2.3'; RootModule = 'Example.Module.psm1' }")
    $script:Package = Join-Path $TestDrive 'package.zip'
    [System.IO.Compression.ZipFile]::CreateFromDirectory($source, $script:Package)
    $script:PackageHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $script:Package).Hash.ToLowerInvariant()

    # The pins of a test, in a file of its own that replaces both pin files
    function script:Set-ModulePin
    {
        [CmdletBinding()]
        param([string]$Module)

        $pins = Join-Path $TestDrive 'tool-pins.json'
        [System.IO.File]::WriteAllText($pins, "{ `"example.module`": { `"version`": `"1.2.3`"$Module } }")
        InModuleScope LocalCheckTools -Parameters @{ Path = $pins } {
            $script:GeneralPinPath = $Path
            $script:ProjectPinPath = "$Path.none"
        }
    }
}

Describe 'Get-PinnedModuleVersion' {
    It 'reads the version of <Name> from the tool pins' -ForEach @(@{ Name = 'PSScriptAnalyzer' }, @{ Name = 'Pester' }) {
        Get-PinnedModuleVersion -Name $Name | Should-MatchString '^\d+\.\d+\.\d+$'
    }

    It 'throws for a module without a pin' {
        { Get-PinnedModuleVersion -Name 'Example.Module' } | Should-Throw -FullyQualifiedErrorId 'ToolUnknown'
    }
}

Describe 'The module pins' {
    It 'name the package of <Name> in the spelling of the Gallery, with a SHA-256' -ForEach @(
        @{ Name = 'PSScriptAnalyzer' }, @{ Name = 'Pester' }
    ) {
        $module = (Get-ToolPin -Name $Name).module
        $module.name | Should-BeString $Name -CaseSensitive
        $module.sha256 | Should-MatchString '^[0-9a-f]{64}\z' -CaseSensitive
    }
}

Describe 'Install-PinnedModule' {
    AfterAll {
        # The other tests read the pins of the repository
        InModuleScope LocalCheckTools -Parameters @{ Paths = $script:PinPaths } {
            $script:GeneralPinPath, $script:ProjectPinPath = $Paths
        }
    }

    BeforeEach {
        $script:Base = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:Modules = Join-Path $script:Base 'Modules'
        $script:Work = Join-Path $script:Base 'work'
        $script:Version = Join-Path $script:Modules 'Example.Module/1.2.3'
        $env:PSModulePath = $script:Modules + [System.IO.Path]::PathSeparator + $script:ModulePath
        Set-ModulePin ", `"module`": { `"name`": `"Example.Module`", `"sha256`": `"$script:PackageHash`" }"
        Mock -ModuleName PinnedModule Get-UserModuleDirectory { $script:Modules }
        Mock -ModuleName PinnedModule Initialize-LocalCheckWorkDirectory { $script:Work }
        Mock -ModuleName PinnedArchive Invoke-WebRequest { Copy-Item -LiteralPath $script:Package -Destination $OutFile }
    }

    AfterEach {
        $env:PSModulePath = $script:ModulePath
    }

    It 'installs nothing when the pinned version is there' {
        Mock -ModuleName PinnedModule Get-Module { 'installed' }
        Install-PinnedModule -Name 'Example.Module'
        Should-Invoke Get-Module -ModuleName PinnedModule -Times 1 -Exactly -ParameterFilter {
            $FullyQualifiedName.Name -eq 'Example.Module' -and $FullyQualifiedName.RequiredVersion -eq '1.2.3'
        }
        Should-NotInvoke Invoke-WebRequest -ModuleName PinnedArchive
    }

    It 'unpacks the package of the Gallery into the folder of the version, without the parts of the package format' {
        Install-PinnedModule -Name 'example.module'

        $files = Get-ChildItem -LiteralPath $script:Version -Recurse -File -Force |
            ForEach-Object { [System.IO.Path]::GetRelativePath($script:Version, $_.FullName).Replace('\', '/') }
        $files | Sort-Object -Culture 'en-US' |
            Should-BeCollection @('en-US/about_Example.help.txt', 'Example.Module.psd1', 'Example.Module.psm1')
        (Get-ChildItem -LiteralPath (Split-Path -Parent $script:Version) -Force).Name | Should-BeString '1.2.3'
        Get-ChildItem -LiteralPath $script:Work -Force | Should-BeCollection @()
        Should-Invoke Invoke-WebRequest -ModuleName PinnedArchive -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://www.powershellgallery.com/api/v2/package/Example.Module/1.2.3' }
    }

    It 'leaves nothing in the module folder after another SHA-256' {
        Set-ModulePin ", `"module`": { `"name`": `"Example.Module`", `"sha256`": `"$('0' * 64)`" }"
        { Install-PinnedModule -Name 'Example.Module' } | Should-Throw -FullyQualifiedErrorId 'ChecksumMismatch'
        Test-Path -LiteralPath $script:Modules | Should-BeFalse
        Get-ChildItem -LiteralPath $script:Work -Force | Should-BeCollection @()
    }

    It 'reports a failed download as a WebException and leaves nothing in the module folder' {
        Mock -ModuleName PinnedArchive Invoke-WebRequest { throw 'offline' }
        $failure = { Install-PinnedModule -Name 'Example.Module' } |
            Should-Throw -ExceptionType ([System.Net.WebException]) -ExceptionMessage 'download of Example.Module 1.2.3 failed: offline'
        $failure.Exception.InnerException.Message | Should-BeString 'offline' -CaseSensitive
        Test-Path -LiteralPath $script:Modules | Should-BeFalse
    }

    It 'keeps the module of another run that installs it in the meantime' {
        Mock -ModuleName PinnedArchive Invoke-WebRequest {
            Copy-Item -LiteralPath $script:Package -Destination $OutFile
            $null = New-Item -ItemType Directory -Path $script:Version -Force
            Set-Content -LiteralPath (Join-Path $script:Version 'Example.Module.psd1') -Value "@{ ModuleVersion = '1.2.3' } # of the other run"
        }
        Install-PinnedModule -Name 'Example.Module'
        Get-Content -LiteralPath (Join-Path $script:Version 'Example.Module.psd1') | Should-BeLikeString '*of the other run'
        (Get-ChildItem -LiteralPath (Split-Path -Parent $script:Version) -Force).Name | Should-BeString '1.2.3'
    }

    It 'replaces a folder of the version that has no manifest' {
        $null = New-Item -ItemType Directory -Path $script:Version -Force
        Set-Content -LiteralPath (Join-Path $script:Version 'stale') -Value 'stale'
        Install-PinnedModule -Name 'Example.Module'
        Test-Path -LiteralPath (Join-Path $script:Version 'stale') | Should-BeFalse
        Test-Path -LiteralPath (Join-Path $script:Version 'Example.Module.psm1') | Should-BeTrue
    }

    It 'throws when PowerShell does not find the module that was unpacked' {
        $env:PSModulePath = $script:ModulePath
        { Install-PinnedModule -Name 'Example.Module' } |
            Should-Throw -ExceptionType ([System.InvalidOperationException]) -ExceptionMessage 'Example.Module 1.2.3 is in *does not find it*'
    }

    It 'downloads nothing for a pin <Case>' -ForEach @(
        @{ Case = 'without a module'; Module = '' }
        @{ Case = 'without the name of the module'; Module = ", `"module`": { `"sha256`": `"$('0' * 64)`" }" }
        @{ Case = 'without a SHA-256'; Module = ', "module": { "name": "Example.Module" }' }
    ) {
        Set-ModulePin $Module
        { Install-PinnedModule -Name 'Example.Module' } |
            Should-Throw -ExceptionType ([System.IO.InvalidDataException]) -ExceptionMessage 'scripts/tool-pins.json has no module with a name and a SHA-256 for Example.Module'
        Should-NotInvoke Invoke-WebRequest -ModuleName PinnedArchive
    }
}

Describe 'The module folder of the current user' {
    It 'is one where PowerShell looks for modules' {
        $env:PSModulePath -split [System.IO.Path]::PathSeparator |
            Should-ContainCollection (InModuleScope PinnedModule { Get-UserModuleDirectory })
    }
}
