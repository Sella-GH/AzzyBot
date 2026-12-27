#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ThirdPartyTestHelpers.ps1')
    Import-ScriptModule 'ThirdPartyNotice'
}

Describe 'Get-ThirdPartyNoticeText' {
    BeforeEach {
        $script:Base = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:Licences = Join-Path $Base 'licences'

        function script:New-PackageItem
        {
            [CmdletBinding()]
            [OutputType([pscustomobject])]
            param([string]$Id, [string]$Text, [bool]$Optional = $false)

            $file = if ($Text) { @{ 'LICENSE' = $Text } } else { @{} }
            $folder = New-PackageFolder (Join-Path $Base 'packages') $Id '1.0.0' '' $file
            return [pscustomobject]@{
                Id = $Id
                Version = '1.0.0'
                Folder = $folder
                Candidate = @($folder)
                Optional = $Optional
            }
        }

        function script:Get-Notice
        {
            [CmdletBinding()]
            [OutputType([pscustomobject])]
            param([object[]]$Package, [hashtable]$Option = @{})

            return Get-ThirdPartyNoticeText -Packages $Package -Product 'Example' -LicenceDirectory $Licences @Option
        }
    }

    It 'writes the heading, the introduction and each text once below the packages that share it, sorted' {
        $packages = (New-PackageItem 'b.package' 'Shared.'), (New-PackageItem 'Z.Package' 'Own.'),
        (New-PackageItem 'A.Package' 'Shared.')

        $result = Get-Notice $packages @{ ProductLicence = 'Example itself is under the MIT Licence (see LICENSE.txt).' }

        $rule = '=' * 78
        $expected = @(
            'Example THIRD-PARTY NOTICES'
            ''
            'Example itself is under the MIT Licence (see LICENSE.txt). This release also contains or'
            'is built from the packages below, which are under their own licences. Packages that'
            'share a licence text are listed together above one copy of it.'
            ''
            $rule, 'Packages:', '  A.Package 1.0.0', '  b.package 1.0.0', $rule, '', 'Shared.', ''
            $rule, 'Packages:', '  Z.Package 1.0.0', $rule, '', 'Own.', ''
        ) -join "`n"
        $result.Text | Should-BeString "$expected`n" -CaseSensitive
        $result.TextCount | Should-Be 2
        $result.Skipped | Should-BeCollection @()
    }

    It 'says nothing about the licence of the product without its sentence' {
        $result = Get-Notice @(New-PackageItem 'A' 'Text.')

        $result.Text.Split("`n")[2] |
            Should-BeString -CaseSensitive 'This release contains or is built from the packages below, which are under their own'
    }

    It 'gives the same text for the packages in another order' {
        $packages = (New-PackageItem 'one' 'Text one.'), (New-PackageItem 'two' 'Text two.'), (New-PackageItem 'three' 'Text one.')

        (Get-Notice $packages).Text |
            Should-BeString (Get-Notice @($packages[2], $packages[1], $packages[0])).Text -CaseSensitive
    }

    It 'keeps texts that differ only in the letter case apart' {
        $result = Get-Notice @((New-PackageItem 'one' 'The text.'), (New-PackageItem 'two' 'THE TEXT.'))

        $result.TextCount | Should-Be 2
        $result.Text | Should-MatchString 'The text\.' -CaseSensitive
        $result.Text | Should-MatchString 'THE TEXT\.' -CaseSensitive
    }

    It 'leaves out an optional pack without a folder or a licence and names it' {
        $gone = [pscustomobject]@{ Id = 'Gone'; Version = '1.0.0'; Folder = $null; Candidate = @('x'); Optional = $true }

        $result = Get-Notice @((New-PackageItem 'Silent' '' $true), $gone, (New-PackageItem 'A' 'Text.'))

        $result.Skipped | Should-BeCollection @('Gone 1.0.0', 'Silent 1.0.0')
        $result.Text | Should-NotMatchString 'Silent|Gone'
    }

    It 'throws for a package without a folder' {
        $gone = [pscustomobject]@{
            Id = 'Gone'
            Version = '1.0.0'
            Folder = $null
            Candidate = @('first', 'second')
            Optional = $false
        }

        { Get-Notice @($gone) } | Should-Throw -ExceptionMessage 'Package Gone 1.0.0 is not in any of: first, second. Publish the project again.'
    }

    It 'throws with the file to add for a package without licence information' {
        { Get-Notice @(New-PackageItem 'Silent.Package' '') } | Should-Throw -ExceptionMessage 'Package Silent.Package 1.0.0 has no licence information*Add its licence text as scripts/licences/packages/silent.package.txt.'
    }
}

Describe 'Export-ThirdPartyNotice' {
    BeforeEach {
        $script:Base = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        Set-RepositoryFile $Base 'App.proj' '<Project><PropertyGroup><ProjectAssetsFile>project.assets.json</ProjectAssetsFile></PropertyGroup></Project>'
        New-AssetsFile (Join-Path $Base 'project.assets.json') (Join-Path $Base 'packages') @{ 'net1/os-cpu' = @('First/1.0.0') }
        $script:Option = @{
            Project = Join-Path $Base 'App.proj'
            Runtime = 'os-cpu'
            Output = Join-Path $Base 'out/deep/NOTICES.txt'
            Product = 'Example'
            LicenceDirectory = Join-Path $Base 'licences'
        }
    }

    It 'writes the file with LF and without a byte order mark and makes its folder' {
        $null = New-PackageFolder (Join-Path $Base 'packages') 'First' '1.0.0' '' @{ 'LICENSE' = "Zeile eins $([char]0xE4)`r`nzwei" }

        $result = Export-ThirdPartyNotice @Option

        $result.Path | Should-BeString $Option.Output
        $result.PackageCount | Should-Be 1
        $result.TextCount | Should-Be 1
        $bytes = [System.IO.File]::ReadAllBytes($Option.Output)
        $bytes[0] | Should-Be ([byte][char]'E')
        $bytes | Should-NotContainCollection 13
        [System.Text.Encoding]::UTF8.GetString($bytes) | Should-BeLikeString "*Zeile eins $([char]0xE4)`nzwei`n`n"
    }

    It 'writes nothing when a package fails' {
        $null = New-PackageFolder (Join-Path $Base 'packages') 'First' '1.0.0' ''

        { Export-ThirdPartyNotice @Option } | Should-Throw -ExceptionMessage '*has no licence information*'
        Test-Path -LiteralPath $Option.Output | Should-BeFalse
    }

    It 'passes the optional packs on' {
        Mock -ModuleName ThirdPartyNotice Get-ThirdPartyPackage { @() }

        $null = Export-ThirdPartyNotice @Option -OptionalPack 'Work.*'

        Should-Invoke Get-ThirdPartyPackage -ModuleName ThirdPartyNotice -Times 1 -Exactly -ParameterFilter {
            $Runtime -eq 'os-cpu' -and $OptionalPack -eq 'Work.*'
        }
    }
}
