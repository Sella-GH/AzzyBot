#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ThirdPartyTestHelpers.ps1')
    Import-ScriptModule 'ThirdPartyPackage'

    function script:Get-Name
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([object[]]$Package)

        return $Package | ForEach-Object { "$($_.Id) $($_.Version)" } | Sort-Object
    }
}

Describe 'Get-ThirdPartyPackage' {
    BeforeEach {
        $script:Base = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:Packages = Join-Path $Base 'packages'
        $script:Dotnet = Join-Path $Base 'dotnet'
        $script:Assets = Join-Path $Base 'project.assets.json'
        $null = New-Item -ItemType Directory -Path $Packages, $Dotnet

        function script:Get-Package
        {
            [CmdletBinding()]
            [OutputType([pscustomobject])]
            param([hashtable]$Option = @{})

            $all = @{ AssetsPath = $Assets; Runtime = 'os-cpu'; DotnetRoot = $Dotnet; PackageFolder = @() }
            foreach ($key in $Option.Keys)
            {
                $all[$key] = $Option[$key]
            }

            return Get-ThirdPartyPackage @all
        }
    }

    It 'takes the packages of the target of the runtime identifier and no project' {
        New-AssetsFile $Assets $Packages @{
            'net1' = @('OnlyWithoutRuntime/1.0.0')
            'net1/os-cpu' = @('First/1.0.0', 'Own/1.0.0')
            'net1/other-cpu' = @('Other/1.0.0')
        } -Project 'Own/1.0.0'
        $null = New-PackageFolder $Packages 'First'

        $found = Get-Package

        Get-Name $found | Should-BeString 'First 1.0.0'
        $found[0].Folder | Should-BeString (Join-Path $Packages 'first/1.0.0')
        $found[0].Optional | Should-BeFalse
    }

    It 'takes a dot of the runtime identifier for a dot and for no other character' {
        New-AssetsFile $Assets $Packages @{ 'net1/osx1-cpu' = @('First/1.0.0') }

        { Get-Package @{ Runtime = 'os.1-cpu' } } | Should-Throw -ExceptionMessage 'There is no target for os.1-cpu*'
    }

    It 'reads a relative restore output from the current location' {
        New-AssetsFile $Assets $Packages @{ 'net1/os-cpu' = @('First/1.0.0') }
        Push-Location -LiteralPath $Base
        try
        {
            Get-Name (Get-Package @{ AssetsPath = 'project.assets.json' }) | Should-BeString 'First 1.0.0'
        }
        finally
        {
            Pop-Location
        }
    }

    It 'takes the packages of every target of the runtime identifier' {
        New-AssetsFile $Assets $Packages @{ 'net1/os-cpu' = @('First/1.0.0'); 'net2/os-cpu' = @('Second/2.0.0') }

        Get-Name (Get-Package) | Should-BeCollection @('First 1.0.0', 'Second 2.0.0')
    }

    It 'takes the downloaded packs at the lower bound of their version, from the package folder or from packs of the dotnet root' {
        New-AssetsFile $Assets $Packages @{ 'net1/os-cpu' = @() } -Download @{
            name = 'Runtime.Pack'
            version = '[9.0.1, 9.0.1]'
        }, @{ name = 'Sdk.Pack'; version = '[2.0.0, 2.0.0]' }
        $null = New-PackageFolder $Packages 'Runtime.Pack' '9.0.1'
        $null = New-Item -ItemType Directory -Path (Join-Path $Dotnet 'packs/Sdk.Pack/2.0.0')

        $found = Get-Package

        Get-Name $found | Should-BeCollection @('Runtime.Pack 9.0.1', 'Sdk.Pack 2.0.0')
        @($found | Where-Object Id -EQ 'Runtime.Pack').Folder | Should-BeString (Join-Path $Packages 'runtime.pack/9.0.1')
        @($found | Where-Object Id -EQ 'Sdk.Pack').Folder | Should-BeString (Join-Path $Dotnet 'packs/Sdk.Pack/2.0.0')
    }

    It 'gives a package without a folder no folder and the folders that were tried' {
        New-AssetsFile $Assets $Packages @{ 'net1/os-cpu' = @('Gone/1.0.0') }

        $found = Get-Package

        $found[0].Folder | Should-BeCollection @()
        $found[0].Candidate | Should-ContainCollection (Join-Path $Packages 'gone/1.0.0')
    }

    It 'looks in the further package folders when the folders of the restore have no package' {
        $more = Join-Path $Base 'more'
        New-AssetsFile $Assets $Packages @{ 'net1/os-cpu' = @('First/1.0.0') }
        $null = New-PackageFolder $more 'First'

        (Get-Package @{ PackageFolder = @($more) })[0].Folder | Should-BeString (Join-Path $more 'first/1.0.0')
    }

    It 'takes the installed optional packs that a wildcard names, each version, and none without a wildcard' {
        New-AssetsFile $Assets $Packages @{ 'net1/os-cpu' = @() }
        foreach ($path in 'Work.Ref/1.0.0', 'Work.Ref/2.0.0', 'Tool.Pack/1.0.0', 'Unrelated/1.0.0')
        {
            $null = New-Item -ItemType Directory -Path (Join-Path $Dotnet "packs/$path")
        }

        Get-Package | Should-BeCollection @()
        $found = Get-Package @{ OptionalPack = 'Work.*' }
        Get-Name $found | Should-BeCollection @('Work.Ref 1.0.0', 'Work.Ref 2.0.0')
        $found.Optional | Should-BeCollection @($true, $true)
        # pwsh -File passes a list as one string
        Get-Name (Get-Package @{ OptionalPack = 'Work.*, Tool.*' }) |
            Should-BeCollection @('Tool.Pack 1.0.0', 'Work.Ref 1.0.0', 'Work.Ref 2.0.0')
    }

    It 'warns about each wildcard that no installed pack matches' {
        New-AssetsFile $Assets $Packages @{ 'net1/os-cpu' = @() }
        $null = New-Item -ItemType Directory -Path (Join-Path $Dotnet 'packs/Work.Ref/1.0.0'), (Join-Path $Dotnet 'packs/Empty.Pack')

        $output = @(
            $request = @{
                AssetsPath = $Assets
                Runtime = 'os-cpu'
                DotnetRoot = $Dotnet
                PackageFolder = @()
                OptionalPack = 'Work.*, Gone.*, Empty.*'
            }
            Get-ThirdPartyPackage @request 3>&1
        )

        $warnings = @($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] } | ForEach-Object { "$_" })
        $warnings | Should-BeCollection @("No installed pack matches 'Gone.*' in the packs folder of $Dotnet.", "No installed pack matches 'Empty.*' in the packs folder of $Dotnet.")
        Get-Name ($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] }) | Should-BeString 'Work.Ref 1.0.0'
    }

    It 'takes the optional packs of every dotnet root, and a version that two of them have from the first' {
        $second = Join-Path $Base 'home/.dotnet'
        New-AssetsFile $Assets $Packages @{ 'net1/os-cpu' = @() }
        $null = New-Item -ItemType Directory -Path (Join-Path $Dotnet 'packs/Work.Ref/1.0.0'),
        (Join-Path $second 'packs/Work.Ref/1.0.0'), (Join-Path $second 'packs/Work.Ref/2.0.0')

        $found = Get-Package @{ OptionalPack = 'Work.*'; DotnetRoot = @($Dotnet, $second) }

        $found.Folder | Should-BeCollection @((Join-Path $Dotnet 'packs/Work.Ref/1.0.0'), (Join-Path $second 'packs/Work.Ref/2.0.0'))
    }

    It 'looks for a pack in the .dotnet folder of the user without a given dotnet root' {
        New-AssetsFile $Assets $Packages @{ 'net1/os-cpu' = @('Gone/1.0.0') }

        (Get-ThirdPartyPackage -AssetsPath $Assets -Runtime 'os-cpu')[0].Candidate |
            Should-ContainCollection (Join-Path $HOME '.dotnet/packs/Gone/1.0.0')
    }

    It 'throws without a restore output' {
        { Get-Package } | Should-Throw -ExceptionMessage 'There is no restore output at *project.assets.json. Publish the project for os-cpu first.'
    }

    It 'throws without a target for the runtime identifier' {
        New-AssetsFile $Assets $Packages @{ 'net1' = @(); 'net1/other-cpu' = @() }

        { Get-Package } | Should-Throw -ExceptionMessage 'There is no target for os-cpu in *'
    }
}

Describe 'Get-ThirdPartyAssetsPath' {
    BeforeAll {
        function script:New-ProjectFile
        {
            [CmdletBinding()]
            [OutputType([string])]
            param([string]$Name, [string]$Property)

            Set-RepositoryFile $TestDrive "$Name/App.proj" "<Project><PropertyGroup>$Property</PropertyGroup></Project>"
            return Join-Path $TestDrive "$Name/App.proj"
        }
    }

    It 'gives ProjectAssetsFile, relative to the folder of the project' {
        $project = New-ProjectFile 'set' '<ProjectAssetsFile>restore/project.assets.json</ProjectAssetsFile>'

        Get-ThirdPartyAssetsPath -Project $project |
            Should-BeString ([System.IO.Path]::GetFullPath((Join-Path $TestDrive 'set/restore/project.assets.json')))
    }

    It 'takes the folder of the restore from MSBuildProjectExtensionsPath when the project has several target frameworks' {
        $project = New-ProjectFile 'several' '<MSBuildProjectExtensionsPath>$(MSBuildProjectDirectory)/obj/</MSBuildProjectExtensionsPath>'

        Get-ThirdPartyAssetsPath -Project $project |
            Should-BeString ([System.IO.Path]::GetFullPath((Join-Path $TestDrive 'several/obj/project.assets.json')))
    }

    It 'takes a path relative to the current location' {
        $null = New-ProjectFile 'relative' '<ProjectAssetsFile>a.json.assets</ProjectAssetsFile>'
        Push-Location (Join-Path $TestDrive 'relative')
        try
        {
            Get-ThirdPartyAssetsPath -Project 'App.proj' |
                Should-BeString ([System.IO.Path]::GetFullPath((Join-Path $TestDrive 'relative/a.json.assets')))
        }
        finally
        {
            Pop-Location
        }
    }

    It 'throws without a project file' {
        { Get-ThirdPartyAssetsPath -Project (Join-Path $TestDrive 'missing.csproj') } | Should-Throw -ExceptionMessage 'There is no project file at *missing.csproj.'
    }

    It 'throws when MSBuild names no path' {
        $project = New-ProjectFile 'none' ''

        { Get-ThirdPartyAssetsPath -Project $project } | Should-Throw -ExceptionMessage 'MSBuild gives no path of project.assets.json for *'
    }
}
