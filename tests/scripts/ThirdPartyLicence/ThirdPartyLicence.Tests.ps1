#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ThirdPartyTestHelpers.ps1')
    Import-ScriptModule 'ThirdPartyLicence'
}

Describe 'Get-ThirdPartyLicenceText' {
    BeforeEach {
        $script:Base = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:Licences = Join-Path $Base 'licences'
        Set-RepositoryFile $Licences 'spdx/MIT.txt' 'MIT License', '', 'Permission is granted.'
        Set-RepositoryFile $Licences 'spdx/Other-1.0.txt' 'The other licence.'

        function script:Get-Text
        {
            [CmdletBinding()]
            [OutputType([string])]
            param([string]$Metadata, [hashtable]$File = @{}, [string]$Id = 'Example.Package')

            $folder = New-PackageFolder (Join-Path $Base 'packages') $Id '1.0.0' $Metadata $File
            return Get-ThirdPartyLicenceText -Id $Id -Version '1.0.0' -Folder $folder -LicenceDirectory $Licences
        }
    }

    It 'reads a relative folder of the package and of the licences from the current location' {
        $packages = Join-Path $Base 'packages'
        $null = New-PackageFolder $packages 'Example.Package' '1.0.0' '<license type="file">terms.txt</license>' @{
            'terms.txt' = 'The terms.'
        }
        Set-RepositoryFile $Licences 'packages/other.package.txt' 'Kept.'
        $null = New-PackageFolder (Join-Path $Base 'packages') 'Other.Package' '1.0.0' ''
        Push-Location -LiteralPath $Base
        try
        {
            $package = @{
                Id = 'Example.Package'
                Version = '1.0.0'
                Folder = 'packages/example.package/1.0.0'
                LicenceDirectory = 'licences'
            }
            Get-ThirdPartyLicenceText @package |
                Should-BeString "The terms.`n" -CaseSensitive
            $package.Id = 'Other.Package'
            $package.Folder = 'packages/other.package/1.0.0'
            Get-ThirdPartyLicenceText @package |
                Should-BeString "Kept.`n" -CaseSensitive
        }
        finally
        {
            Pop-Location
        }
    }

    It 'takes the licence and notice files of the package before every other source' {
        Set-RepositoryFile $Licences 'packages/example.package.txt' 'Kept.'

        $found = Get-Text '<license type="expression">MIT</license><licenseUrl>https://example.test</licenseUrl>' @{
            'LICENSE.md' = 'The licence.'
            'ThirdPartyNotices.txt' = 'Notices.'
            'readme.md' = 'No licence.'
        }

        $found | Sort-Object | Should-BeCollection @("Notices.`n", "The licence.`n")
    }

    It 'adds the notices of others in <File> to the licence and never takes them for it' -ForEach @(
        @{ File = 'THIRD-PARTY-NOTICES.TXT' }
        @{ File = 'ThirdPartyNotices.txt' }
        @{ File = 'NOTICE' }
    ) {
        $found = Get-Text '<license type="expression">Other-1.0</license><copyright>(c) Example</copyright>' @{ $File = 'Notices.' }
        $found | Should-BeCollection @("(c) Example`n`nThe other licence.`n", "Notices.`n")
    }

    It 'adds the notices to <Case>' -ForEach @(
        @{
            Case = 'the file that the nuspec names'
            Metadata = '<license type="file">terms.txt</license>'
            Kept = $false
            Expected = "The terms.`n"
        }
        @{ Case = 'the text of the package'; Metadata = ''; Kept = $true; Expected = "Kept.`n" }
        @{
            Case = 'the address of the licence'
            Metadata = '<licenseUrl>https://example.test/licence</licenseUrl>'
            Kept = $false
            Expected = "No licence file ships in the package. Its licence is published at:`nhttps://example.test/licence`n"
        }
    ) {
        if ($Kept)
        {
            Set-RepositoryFile $Licences 'packages/example.package.txt' 'Kept.'
        }
        $file = @{ 'ThirdPartyNotices.txt' = 'Notices.' }
        if ($Metadata -like '*terms.txt*')
        {
            $file['terms.txt'] = 'The terms.'
        }
        Get-Text $Metadata $file | Should-BeCollection @($Expected, "Notices.`n")
    }

    It 'takes a notices file as the licence when the nuspec names it, and once' {
        Get-Text '<license type="file">NOTICE.txt</license>' @{ 'NOTICE.txt' = 'The terms.' } |
            Should-BeString "The terms.`n" -CaseSensitive
    }

    It 'takes the file that the nuspec names, also in a folder of the package' {
        $found = Get-Text '<license type="file">docs\terms.txt</license>' @{ 'docs/terms.txt' = 'The terms.' }

        $found | Should-BeString "The terms.`n" -CaseSensitive
    }

    It 'writes each text with LF, without a byte order mark, without blanks at line ends and with one line end' {
        $found = Get-Text '' @{ 'LICENSE' = "$([char]0xFEFF)`r`n one  `r`ntwo `r`n`r`n" }

        $found | Should-BeString " one`ntwo`n" -CaseSensitive
    }

    It 'puts the copyright of the nuspec below the title of the MIT text' {
        $found = Get-Text '<license type="expression">MIT</license><copyright>Copyright $0 by Example</copyright>'

        $found | Should-BeString "MIT License`n`nCopyright `$0 by Example`n`nPermission is granted.`n" -CaseSensitive
    }

    It 'puts the copyright in front of every other text, and takes the authors without a copyright' {
        $found = Get-Text '<license type="expression">Other-1.0</license><authors>Example Authors</authors>'

        $found | Should-BeString "Copyright (c) Example Authors`n`nThe other licence.`n" -CaseSensitive
    }

    It 'throws with the file to add for an expression without a text, also when a text of the package exists' {
        Set-RepositoryFile $Licences 'packages/example.package.txt' 'Kept.'

        { Get-Text '<license type="expression">BSD-3-Clause</license>' } | Should-Throw -ExceptionMessage "Package Example.Package 1.0.0 is licensed under 'BSD-3-Clause'. Add the text of that licence as scripts/licences/spdx/BSD-3-Clause.txt."
    }

    It 'refuses the expression <Expression>, which would leave the folder of the texts or is none' -ForEach @(
        @{ Expression = '../../x' }
        @{ Expression = '..\..\x' }
        @{ Expression = 'C:x' }
    ) {
        Set-RepositoryFile $Base 'x.txt' 'Not a licence.'

        { Get-Text "<license type=`"expression`">$Expression</license>" } | Should-Throw -ExceptionMessage "Package Example.Package 1.0.0 names the licence expression '$Expression', which holds a character that no SPDX expression has."
    }

    It 'refuses the id <Id>, which is a path or holds a character that no package id has' -ForEach @(
        @{ Id = '../x' }
        @{ Id = '..\x' }
        @{ Id = 'C:x' }
        @{ Id = 'a b' }
    ) {
        Set-RepositoryFile $Licences 'x.txt' 'Not a licence.'
        $folder = Join-Path $Base 'pack'
        $null = New-Item -ItemType Directory -Path $folder

        { Get-ThirdPartyLicenceText -Id $Id -Version '1.0.0' -Folder $folder -LicenceDirectory $Licences } |
            Should-Throw -ExceptionMessage "Package '$Id' 1.0.0 has an id with a character that no package id has."
    }

    It 'refuses the licence file <Name> outside the folder of the package' -ForEach @(
        @{ Name = '../../secret.txt' }
        @{ Name = '..\..\secret.txt' }
        @{ Name = 'docs/../../../secret.txt' }
    ) {
        Set-RepositoryFile $Base 'packages/secret.txt' 'Secret.'

        { Get-Text "<license type=`"file`">$Name</license>" } | Should-Throw -ExceptionMessage "Package Example.Package 1.0.0 names the licence file '$Name', which is outside the folder of the package."
    }

    It 'takes the text of the package before the address of the licence' {
        Set-RepositoryFile $Licences 'packages/example.package.txt' 'Kept.'

        Get-Text '<licenseUrl>https://example.test/licence</licenseUrl>' | Should-BeString "Kept.`n" -CaseSensitive
    }

    It 'names the address of the licence when it has no other text' {
        Get-Text '<licenseUrl>https://example.test/licence</licenseUrl>' |
            Should-BeString -CaseSensitive "No licence file ships in the package. Its licence is published at:`nhttps://example.test/licence`n"
    }

    It 'gives nothing for <Case>' -ForEach @(
        @{ Case = 'a package without licence information'; Metadata = '<authors>Example</authors>'; File = @{} }
        @{
            Case = 'a package that holds only the notices of others'
            Metadata = '<authors>Example</authors>'
            File = @{ 'NOTICE' = 'Notices.' }
        }
        @{
            Case = 'the address that NuGet writes for a licence file'
            Metadata = '<license type="file">gone.txt</license><licenseUrl>https://aka.ms/deprecateLicenseUrl</licenseUrl>'
            File = @{}
        }
    ) {
        Get-Text $Metadata $File | Should-BeCollection @()
    }

    It 'reads a folder without a nuspec for its files' {
        $folder = Join-Path $Base 'pack'
        Set-RepositoryFile $folder 'LICENSE.TXT' 'Pack.'

        Get-ThirdPartyLicenceText -Id 'Pack' -Version '1.0.0' -Folder $folder -LicenceDirectory $Licences |
            Should-BeString "Pack.`n" -CaseSensitive
    }
}

Describe 'The licence texts of scripts/licences/spdx' {
    It 'work with a copyright line for <_>' -ForEach 'MIT', 'Apache-2.0' {
        $texts = @{
            'MIT' = (Join-Path $script:Scripts 'licences/spdx/MIT.txt')
            'Apache-2.0' = (Join-Path $script:Scripts 'licences/spdx/Apache-2.0.txt')
        }
        $folder = New-PackageFolder (Join-Path $TestDrive "shipped-$_") 'Example' '1.0.0' "<license type=`"expression`">$_</license><copyright>Copyright 2001 Example</copyright>"

        $licences = Split-Path -Parent (Split-Path -Parent $texts[$_])
        $found = Get-ThirdPartyLicenceText -Id 'Example' -Version '1.0.0' -Folder $folder -LicenceDirectory $licences

        @($found -split "`n" | Where-Object { $_ -ceq 'Copyright 2001 Example' }).Count | Should-Be 1
        $found | Should-MatchString 'Permission is hereby granted|Apache License'
    }
}

Describe 'The ignore file of scripts/licences' {
    It 'keeps the text of a package in Git with the rule <_> in the root' -ForEach '**/[Pp]ackages/*', 'packages/', '*.txt' {
        $repository = New-Repository 'kept' @{ '.gitignore' = $_ }
        $text = 'scripts/licences/packages/example.package.txt'
        Set-RepositoryFile $repository $text 'Kept.'
        git -C $repository status --porcelain --untracked-files=all | Should-BeCollection @()

        Copy-Item -LiteralPath (Join-Path $script:Scripts 'licences/.gitignore') -Destination (Join-Path $repository 'scripts/licences/.gitignore')

        git -C $repository status --porcelain --untracked-files=all | Should-ContainCollection "?? $text"
    }
}
