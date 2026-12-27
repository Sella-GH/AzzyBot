#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'GitHubApi', 'LocalCheckTools', 'ToolPin'
    $script:GeneralSource = Join-Path $script:Scripts 'tool-pins.json'
    $script:PinPaths = InModuleScope LocalCheckTools { $script:GeneralPinPath, $script:ProjectPinPath }

    function script:New-Release
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Tag, [switch]$Draft, [switch]$Prerelease)

        return [pscustomobject]@{ tag_name = $Tag; draft = [bool]$Draft; prerelease = [bool]$Prerelease }
    }

    # The content that the mocked download writes for an archive is its name, so its hash is the one of the name
    function script:Get-NameHash
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Name)

        $hash = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Name))

        return [System.Convert]::ToHexString($hash).ToLowerInvariant()
    }

    function script:New-ReleaseWithAsset
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Tool, [string]$Version)

        $assets = foreach ($name in (Get-ToolArchive -Tool $Tool -Version $Version).Name | Sort-Object -Unique)
        {
            [pscustomobject]@{ name = $name; digest = "sha256:$(Get-NameHash $name)" }
        }
        return [pscustomobject]@{ tag_name = $Version; assets = @($assets) }
    }

    # What the Gallery says about a package, by default with the hash of the name that the mocked download writes
    function script:New-GalleryEntry
    {
        [CmdletBinding()]
        [OutputType([xml])]
        param([string]$Name, [string]$Algorithm = 'SHA512', [string]$Hash)

        if (-not $Hash)
        {
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($Name)
            $Hash = [System.Convert]::ToBase64String([System.Security.Cryptography.SHA512]::HashData($bytes))
        }
        return [xml]"<entry xmlns=`"http://www.w3.org/2005/Atom`" xmlns:m=`"urn:m`" xmlns:d=`"urn:d`"><m:properties><d:PackageHash>$Hash</d:PackageHash><d:PackageHashAlgorithm>$Algorithm</d:PackageHashAlgorithm></m:properties></entry>"
    }

    # A project pin with one archive for both Mac platforms, a Docker image and no comment
    function script:Get-ProjectPinText
    {
        [CmdletBinding()]
        [OutputType([string])]
        param()

        $hash = '0' * 64
        $pins = [ordered]@{
            codeql = [ordered]@{
                version = '1.0.0'; repository = 'github/codeql-action'; tag = 'codeql-bundle-v{0}'; note = 'kept'
                archives = [ordered]@{
                    'linux-x64' = [ordered]@{ name = 'codeql-bundle-linux64.tar.gz'; sha256 = $hash }
                    'osx-x64' = [ordered]@{ name = 'codeql-bundle-osx64.tar.gz'; sha256 = $hash }
                    'osx-arm64' = [ordered]@{ name = 'codeql-bundle-osx64.tar.gz'; sha256 = $hash }
                }
            }
            server = [ordered]@{ version = '3.0.0'; image = 'example/server' }
        }

        return ($pins | ConvertTo-Json -Depth 10).ReplaceLineEndings("`n") + "`n"
    }
}

AfterAll {
    # A later test file of the same session may reuse this module
    InModuleScope LocalCheckTools -Parameters @{ Paths = $script:PinPaths } {
        $script:GeneralPinPath, $script:ProjectPinPath = $Paths
    }
}

Describe 'The tool pins' {
    BeforeEach {
        $script:General = Join-Path $TestDrive 'tool-pins.json'
        Copy-Item -Path $script:GeneralSource -Destination $script:General
        $script:Project = Join-Path $TestDrive 'tool-pins-project.json'
        [System.IO.File]::WriteAllText($script:Project, (Get-ProjectPinText))
        InModuleScope LocalCheckTools -Parameters @{ GeneralPath = $script:General; ProjectPath = $script:Project } {
            $script:GeneralPinPath = $GeneralPath
            $script:ProjectPinPath = $ProjectPath
        }
        $script:Before = [System.IO.File]::ReadAllText($script:General)
        $script:ProjectBefore = [System.IO.File]::ReadAllText($script:Project)
        $script:Downloads = Join-Path $TestDrive "downloads-$([guid]::NewGuid().ToString('N'))"
        $null = New-Item -ItemType Directory -Path $script:Downloads
        Mock -ModuleName ToolPin Write-Host {}
        Mock -ModuleName PinnedArchive Invoke-WebRequest {
            [System.IO.File]::WriteAllText($OutFile, (Split-Path -Leaf $OutFile))
        }
    }

    Context 'Get-ToolPinTarget' {
        It 'takes the highest stable release and not the one published last' {
            Mock -ModuleName ToolPin Invoke-GitHubApi {
                New-Release '5.9.2'
                New-Release '6.10.0'
                New-Release '6.9.0'
                New-Release '7.0.0' -Prerelease
                New-Release '8.0.0' -Draft
                New-Release '9.0.0-rc1'
            }
            Get-ToolPinTarget -Tool 'pester' | Should-BeString '6.10.0'
            Should-Invoke Invoke-GitHubApi -ModuleName ToolPin -Times 1 -Exactly -ParameterFilter { $Uri -eq 'repos/pester/Pester/releases?per_page=100' }
        }

        It 'takes the prefix off the tag and skips a tag without it' {
            Mock -ModuleName ToolPin Invoke-GitHubApi { New-Release 'v1.2.3'; New-Release '9.9.9' }
            Get-ToolPinTarget -Tool 'gitleaks' | Should-BeString '1.2.3'
        }

        It 'takes a dot in the prefix of a tag for a dot and for no other character' {
            [System.IO.File]::WriteAllText($script:Project, '{ "own": { "version": "1.0.0", "repository": "example/own", "tag": "tool.{0}" } }')
            Mock -ModuleName ToolPin Invoke-GitHubApi { New-Release 'tool.1.0.0'; New-Release 'toolx9.0.0' }
            Get-ToolPinTarget -Tool 'own' | Should-BeString '1.0.0'
        }

        It 'stays on the line of the pin' {
            [System.IO.File]::WriteAllText($script:Project, '{ "own": { "version": "7.6.1", "repository": "example/own", "tag": "v{0}", "line": "7.6" } }')
            Mock -ModuleName ToolPin Invoke-GitHubApi { New-Release 'v7.6.2'; New-Release 'v7.60.0'; New-Release 'v7.7.0' }
            Get-ToolPinTarget -Tool 'own' | Should-BeString '7.6.2'
        }

        It 'throws when the repository has no stable release' {
            Mock -ModuleName ToolPin Invoke-GitHubApi { New-Release 'v1.2.3' -Prerelease }
            { Get-ToolPinTarget -Tool 'gitleaks' } | Should-Throw -FullyQualifiedErrorId 'ToolReleaseNotFound'
        }

        It 'takes the version of the pinned action for CodeQL and not the newest bundle' {
            Mock -ModuleName ToolPin Invoke-GitHubApi { New-Release 'codeql-bundle-v9.9.9' }
            Mock -ModuleName ToolPin Get-CodeQLActionVersion { '2.1.0' }
            Get-ToolPinTarget -Tool 'CodeQL' | Should-BeString '2.1.0'
        }

        It 'refuses a pin without repository and names its file' {
            { Get-ToolPinTarget -Tool 'server' } |
                Should-Throw -FullyQualifiedErrorId 'ToolRepositoryMissing' -ExceptionMessage '*scripts/tool-pins-project.json*'
        }
    }

    Context 'Get-CodeQLActionVersion' {
        BeforeEach {
            $script:Workflow = Join-Path $TestDrive 'codeql.yml'
            $defaults = '{ "bundleVersion": "codeql-bundle-v2.1.0", "cliVersion": "2.1.0" }'
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($defaults)
            $script:Content = [System.Convert]::ToBase64String($bytes, 'InsertLineBreaks')
            Mock -ModuleName ToolPin Invoke-GitHubApi { [pscustomobject]@{ content = $script:Content } }
        }

        It 'reads the default version at the commit that the workflow pins' {
            $script:Commit = 'a1' * 20
            Set-Content -Path $script:Workflow -Value "uses: github/codeql-action/init@$script:Commit # v4.0.0"
            InModuleScope ToolPin -Parameters @{ Workflow = $script:Workflow } {
                Get-CodeQLActionVersion -WorkflowPath $Workflow
            } | Should-BeString '2.1.0'
            Should-Invoke Invoke-GitHubApi -ModuleName ToolPin -Times 1 -Exactly -ParameterFilter { $Uri -eq "repos/github/codeql-action/contents/src/defaults.json?ref=$script:Commit" }
        }

        It 'throws when the workflow pins the action to no commit' {
            Set-Content -Path $script:Workflow -Value 'uses: github/codeql-action/init@v4'
            {
                InModuleScope ToolPin -Parameters @{ Workflow = $script:Workflow } {
                    Get-CodeQLActionVersion -WorkflowPath $Workflow
                }
            } | Should-Throw -FullyQualifiedErrorId 'CodeQLActionNotFound'
            Should-NotInvoke Invoke-GitHubApi -ModuleName ToolPin
        }
    }

    Context 'Get-OutdatedToolPin' {
        It 'lists the pins of all files with another version than the target, and no pin without repository' {
            Mock -ModuleName ToolPin Get-ToolPinTarget {
                if ($Tool -in 'gitleaks', 'codeql') { '99.0.0' } else { (Get-ToolPin -Name $Tool).version }
            }
            $outdated = @(Get-OutdatedToolPin)
            $outdated.Tool | Should-BeCollection @('codeql', 'gitleaks')
            $outdated.Shared | Should-BeCollection @($false, $true)
            $outdated[1].Pinned | Should-BeString (Get-ToolPin -Name 'gitleaks').version
            $outdated[1].Target | Should-BeString '99.0.0'
            $outdated[1].Uri | Should-BeString 'https://github.com/gitleaks/gitleaks/releases/tag/v99.0.0'
            Should-NotInvoke Get-ToolPinTarget -ModuleName ToolPin -ParameterFilter { $Tool -eq 'server' }
        }

        It 'lists nothing when every pin has the target version' {
            Mock -ModuleName ToolPin Get-ToolPinTarget { (Get-ToolPin -Name $Tool).version }
            Get-OutdatedToolPin | Should-BeCollection @()
        }
    }

    Context 'Set-ToolPin' {
        It 'writes the version and the hash of every platform of a general pin and leaves the other lines as they are' {
            $script:Release = New-ReleaseWithAsset 'gitleaks' '9.8.7'
            Mock -ModuleName ToolPin Invoke-GitHubApi { $script:Release }
            $old = Get-ToolPin -Name 'gitleaks'

            Set-ToolPin -Tool 'gitleaks' -Version '9.8.7' -DownloadDirectory $script:Downloads

            $expected = $script:Before.Replace("`"$($old.version)`"", '"9.8.7"')
            foreach ($archive in Get-ToolArchive -Tool 'gitleaks' -Version '9.8.7')
            {
                $expected = $expected.Replace($old.archives.($archive.Platform).sha256, (Get-NameHash $archive.Name))
            }
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $expected -CaseSensitive
            [System.IO.File]::ReadAllText($script:Project) | Should-BeString $script:ProjectBefore -CaseSensitive
            Should-Invoke Invoke-GitHubApi -ModuleName ToolPin -Times 1 -Exactly -ParameterFilter { $Uri -eq 'repos/gitleaks/gitleaks/releases/tags/v9.8.7' }
            Should-Invoke Invoke-WebRequest -ModuleName PinnedArchive -Times 6 -Exactly
            Get-ChildItem -Path $script:Downloads | Should-BeCollection @()
        }

        It 'writes a project pin in its file and downloads an archive of two platforms once' {
            $script:Release = New-ReleaseWithAsset 'codeql' '9.8.7'
            Mock -ModuleName ToolPin Invoke-GitHubApi { $script:Release }

            Set-ToolPin -Tool 'CodeQL' -Version '9.8.7' -DownloadDirectory $script:Downloads

            $expected = $script:ProjectBefore.Replace('"1.0.0"', '"9.8.7"')
            $expected = [regex]::Replace($expected, '("name": "([^"]+)",\s+"sha256": )"0{64}"', { param($match) "$($match.Groups[1].Value)`"$(Get-NameHash $match.Groups[2].Value)`"" })
            [System.IO.File]::ReadAllText($script:Project) | Should-BeString $expected -CaseSensitive
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $script:Before -CaseSensitive
            Should-Invoke Invoke-WebRequest -ModuleName PinnedArchive -Times 2 -Exactly
        }

        It 'takes the hashes of a publisher with a server of its own from its list' {
            [System.IO.File]::WriteAllText($script:Project, "{ `"own`": { `"version`": `"1.0.0`", `"repository`": `"example/own`", `"tag`": `"v{0}`", `"download`": `"https://example.test/v{0}`", `"checksums`": `"SUMS.txt`", `"archives`": { `"win-x64`": { `"name`": `"win-x64/own.exe`", `"sha256`": `"$('0' * 64)`" } } } }")
            Mock -ModuleName ToolPin Invoke-GitHubApi { throw 'GitHub was asked' }
            Mock -ModuleName ToolPin Invoke-RestMethod { "$('1' * 64)  other.zip`n$(Get-NameHash 'own.exe')  win-x64/own.exe`n" }

            Set-ToolPin -Tool 'own' -Version '9.8.7' -DownloadDirectory $script:Downloads

            (Get-ToolPin -Name 'own').archives.'win-x64'.sha256 | Should-BeString (Get-NameHash 'own.exe') -CaseSensitive
            Should-Invoke Invoke-RestMethod -ModuleName ToolPin -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://example.test/v9.8.7/SUMS.txt' }
            Should-Invoke Invoke-WebRequest -ModuleName PinnedArchive -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://example.test/v9.8.7/win-x64/own.exe' }
        }

        It 'writes nothing when that list <Case>' -ForEach @(
            @{ Case = 'lacks the archive'; Text = "$('1' * 64)  other.zip"; ErrorId = 'ToolArchiveNotFound' }
            @{ Case = 'cannot be read'; Text = $null; ErrorId = 'ToolReleaseNotFound' }
        ) {
            $content = "{ `"own`": { `"version`": `"1.0.0`", `"repository`": `"example/own`", `"tag`": `"v{0}`", `"download`": `"https://example.test/v{0}`", `"checksums`": `"SUMS.txt`", `"archives`": { `"win-x64`": { `"name`": `"own.exe`", `"sha256`": `"$('0' * 64)`" } } } }"
            [System.IO.File]::WriteAllText($script:Project, $content)
            $script:Listed = $Text
            Mock -ModuleName ToolPin Invoke-RestMethod { $script:Listed ?? $(throw 'offline') }

            { Set-ToolPin -Tool 'own' -Version '9.8.7' -DownloadDirectory $script:Downloads } |
                Should-Throw -FullyQualifiedErrorId $ErrorId
            Should-NotInvoke Invoke-WebRequest -ModuleName PinnedArchive
            [System.IO.File]::ReadAllText($script:Project) | Should-BeString $content -CaseSensitive
        }

        It 'keeps two archives apart whose names differ only in capital letters' {
            $names = 'bundle.tar.gz', 'Bundle.tar.gz'
            [System.IO.File]::WriteAllText($script:Project, "{ `"own`": { `"version`": `"1.0.0`", `"repository`": `"example/own`", `"tag`": `"v{0}`", `"archives`": { `"linux-x64`": { `"name`": `"$($names[0])`", `"sha256`": `"$('0' * 64)`" }, `"osx-x64`": { `"name`": `"$($names[1])`", `"sha256`": `"$('0' * 64)`" } } } }")
            $script:Release = [pscustomobject]@{
                assets = @(foreach ($name in $names) { [pscustomobject]@{ name = $name; digest = "sha256:$(Get-NameHash $name)" } })
            }
            Mock -ModuleName ToolPin Invoke-GitHubApi { $script:Release }

            Set-ToolPin -Tool 'own' -Version '9.8.7' -DownloadDirectory $script:Downloads

            $archives = (Get-ToolPin -Name 'own').archives
            $archives.'linux-x64'.sha256 | Should-BeString (Get-NameHash $names[0]) -CaseSensitive
            $archives.'osx-x64'.sha256 | Should-BeString (Get-NameHash $names[1]) -CaseSensitive
        }

        It 'writes the version and the SHA-256 of the package of a module that fits the published hash' {
            Mock -ModuleName ToolPin Invoke-GitHubApi { [pscustomobject]@{ tag_name = '9.8.7'; assets = @() } }
            Mock -ModuleName ToolPin Invoke-RestMethod { New-GalleryEntry 'Pester.9.8.7.zip' }
            $old = Get-ToolPin -Name 'pester'

            Set-ToolPin -Tool 'pester' -Version '9.8.7' -DownloadDirectory $script:Downloads

            $expected = $script:Before.Replace("`"$($old.version)`"", '"9.8.7"').
            Replace($old.module.sha256, (Get-NameHash 'Pester.9.8.7.zip'))
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $expected -CaseSensitive
            Should-Invoke Invoke-RestMethod -ModuleName ToolPin -Times 1 -Exactly -ParameterFilter { $Uri -eq "https://www.powershellgallery.com/api/v2/Packages(Id='Pester',Version='9.8.7')" }
            Should-Invoke Invoke-WebRequest -ModuleName PinnedArchive -Times 1 -Exactly -ParameterFilter { $Uri -eq 'https://www.powershellgallery.com/api/v2/package/Pester/9.8.7' }
            Get-ChildItem -Path $script:Downloads | Should-BeCollection @()
        }

        It 'writes nothing when the package does not match the published hash' {
            Mock -ModuleName ToolPin Invoke-GitHubApi { [pscustomobject]@{ tag_name = '9.8.7'; assets = @() } }
            Mock -ModuleName ToolPin Invoke-RestMethod { New-GalleryEntry 'another package' }
            { Set-ToolPin -Tool 'pester' -Version '9.8.7' -DownloadDirectory $script:Downloads } |
                Should-Throw -FullyQualifiedErrorId 'ChecksumMismatch'
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $script:Before -CaseSensitive
        }

        It 'downloads and writes nothing when the Gallery gives <Case>' -ForEach @(
            @{ Case = 'another algorithm'; Entry = @{ Algorithm = 'SHA256' } }
            @{ Case = 'no hash'; Entry = @{ Hash = ' ' } }
            @{ Case = 'a hash of another length'; Entry = @{ Hash = 'YWJj' } }
        ) {
            $script:Entry = $Entry
            Mock -ModuleName ToolPin Invoke-GitHubApi { [pscustomobject]@{ tag_name = '9.8.7'; assets = @() } }
            Mock -ModuleName ToolPin Invoke-RestMethod { New-GalleryEntry 'Pester.9.8.7.zip' @script:Entry }
            { Set-ToolPin -Tool 'pester' -Version '9.8.7' -DownloadDirectory $script:Downloads } |
                Should-Throw -FullyQualifiedErrorId 'ToolDigestNotFound'
            Should-NotInvoke Invoke-WebRequest -ModuleName PinnedArchive
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $script:Before -CaseSensitive
        }

        It 'writes nothing when the Gallery cannot be asked' {
            Mock -ModuleName ToolPin Invoke-GitHubApi { [pscustomobject]@{ tag_name = '9.8.7'; assets = @() } }
            Mock -ModuleName ToolPin Invoke-RestMethod { throw 'offline' }
            $failure = { Set-ToolPin -Tool 'pester' -Version '9.8.7' -DownloadDirectory $script:Downloads } |
                Should-Throw -FullyQualifiedErrorId 'ToolReleaseNotFound'
            $failure.Exception.InnerException.Message | Should-BeString 'offline' -CaseSensitive
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $script:Before -CaseSensitive
        }

        It 'keeps the <Case> line endings of the file' -ForEach @(
            @{ Case = 'LF'; NewLine = "`n" }
            @{ Case = 'CRLF'; NewLine = "`r`n" }
        ) {
            [System.IO.File]::WriteAllText($script:General, $script:Before.ReplaceLineEndings($NewLine))
            Mock -ModuleName ToolPin Invoke-GitHubApi { [pscustomobject]@{ tag_name = '9.8.7'; assets = @() } }
            Mock -ModuleName ToolPin Invoke-RestMethod { New-GalleryEntry 'Pester.9.8.7.zip' }
            $old = Get-ToolPin -Name 'pester'
            Set-ToolPin -Tool 'pester' -Version '9.8.7' -DownloadDirectory $script:Downloads
            $expected = $script:Before.ReplaceLineEndings($NewLine).Replace("`"$($old.version)`"", '"9.8.7"').
            Replace($old.module.sha256, (Get-NameHash 'Pester.9.8.7.zip'))
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $expected -CaseSensitive
        }

        It 'writes nothing when the last archive does not match the published hash' {
            $script:Release = New-ReleaseWithAsset 'gitleaks' '9.8.7'
            $script:Release.assets[-1].digest = "sha256:$('0' * 64)"
            Mock -ModuleName ToolPin Invoke-GitHubApi { $script:Release }
            { Set-ToolPin -Tool 'gitleaks' -Version '9.8.7' -DownloadDirectory $script:Downloads } |
                Should-Throw -FullyQualifiedErrorId 'ChecksumMismatch'
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $script:Before -CaseSensitive
        }

        It 'downloads and writes nothing for a release with <Case>' -ForEach @(
            @{ Case = 'an archive without a digest'; Digest = $null; ErrorId = 'ToolDigestNotFound' }
            @{ Case = 'an archive with another kind of digest'; Digest = "sha512:$('0' * 128)"; ErrorId = 'ToolDigestNotFound' }
            @{ Case = 'a missing archive'; Missing = $true; ErrorId = 'ToolArchiveNotFound' }
        ) {
            $script:Release = New-ReleaseWithAsset 'gitleaks' '9.8.7'
            if ($_.ContainsKey('Missing'))
            {
                $script:Release.assets = @($script:Release.assets | Select-Object -SkipLast 1)
            }
            else
            {
                $script:Release.assets[-1].digest = $Digest
            }
            Mock -ModuleName ToolPin Invoke-GitHubApi { $script:Release }
            { Set-ToolPin -Tool 'gitleaks' -Version '9.8.7' -DownloadDirectory $script:Downloads } |
                Should-Throw -FullyQualifiedErrorId $ErrorId
            Should-NotInvoke Invoke-WebRequest -ModuleName PinnedArchive
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $script:Before -CaseSensitive
        }

        It 'writes nothing for a version that has no release' {
            Mock -ModuleName ToolPin Invoke-GitHubApi { throw 'offline' }
            $failure = { Set-ToolPin -Tool 'pester' -Version '9.8.7' -DownloadDirectory $script:Downloads } |
                Should-Throw -FullyQualifiedErrorId 'ToolReleaseNotFound'
            $failure.Exception.InnerException.Message | Should-BeString 'offline' -CaseSensitive
            [System.IO.File]::ReadAllText($script:General) | Should-BeString $script:Before -CaseSensitive
        }

        It 'refuses a pin without repository' {
            { Set-ToolPin -Tool 'server' -Version '9.8.7' -DownloadDirectory $script:Downloads } |
                Should-Throw -FullyQualifiedErrorId 'ToolRepositoryMissing'
            [System.IO.File]::ReadAllText($script:Project) | Should-BeString $script:ProjectBefore -CaseSensitive
        }
    }
}
