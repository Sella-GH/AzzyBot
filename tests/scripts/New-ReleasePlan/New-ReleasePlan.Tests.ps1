#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    $script:ReleasePlan = Join-Path $script:Scripts 'New-ReleasePlan.ps1'

    function script:New-ReleaseRepository
    {
        <#
        .SYNOPSIS
        A repository with a version and a changelog in its first commit, and the given tags on it.
        #>
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [string]$Version = '2.12.0',

            [string[]]$Changelog = @('## Unreleased', '', "## $Version - 2026-12-27", '### Fixes', '- A fix'),

            [string[]]$Tag = @()
        )

        $ErrorActionPreference = 'Stop'
        $PSNativeCommandUseErrorActionPreference = $true
        $props = '<Project>', '  <PropertyGroup>', "    <Version>$Version</Version>", '  </PropertyGroup>', '</Project>'
        $root = New-Repository 'release' @{ 'Directory.Build.props' = $props; 'CHANGELOG.md' = $Changelog }
        # The settings of the machine must not sign a tag
        git -C $root config tag.gpgsign false
        foreach ($name in $Tag)
        {
            git -C $root tag $name
        }

        return $root
    }

    function script:Get-Plan
    {
        <#
        .SYNOPSIS
        The plan for the commit that is checked out, with the notes in notes.md of the repository.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory)]
            [string]$Root,

            [string]$Ref = 'refs/heads/main',

            [string[]]$PublishedTag = @()
        )

        $ErrorActionPreference = 'Stop'
        $PSNativeCommandUseErrorActionPreference = $true
        $commit = git -C $Root rev-parse HEAD
        $notes = Join-Path $Root 'notes.md'

        return & $script:ReleasePlan -Root $Root -Ref $Ref -Commit $commit -PublishedTag $PublishedTag -NotesPath $notes
    }
}

Describe 'New-ReleasePlan.ps1' {
    It 'gives the highest release every tag' {
        $root = New-ReleaseRepository -Version '2.12.0' -Tag 'v2.11.0', 'v2.11.1'
        Add-RepositoryCommit $root

        $plan = Get-Plan -Root $root

        $plan.Version | Should-BeString '2.12.0'
        $plan.Prerelease | Should-BeFalse
        $plan.Latest | Should-BeTrue
        $plan.ImageTags | Should-BeCollection @('2.12.0', '2.12', '2', 'latest')
    }

    It 'gives <Version> the tags <Expected> beside the tags <Tag>' -ForEach @(
        # A patch of an older minor
        @{ Version = '2.10.1'; Tag = @('v2.10.0', 'v2.11.0'); Expected = @('2.10.1', '2.10'); Latest = $false }
        # An older major
        @{ Version = '1.11.0'; Tag = @('v1.10.0', 'v2.0.0'); Expected = @('1.11.0', '1.11'); Latest = $false }
        # A lower patch than one that is there
        @{ Version = '2.11.1'; Tag = @('v2.11.2'); Expected = @('2.11.1'); Latest = $false }
        # 2.10.0 is higher than 2.9.1 as a number and lower as a text
        @{ Version = '2.10.0'; Tag = @('v2.9.1'); Expected = @('2.10.0', '2.10', '2', 'latest'); Latest = $true }
        @{ Version = '2.9.2'; Tag = @('v2.10.0'); Expected = @('2.9.2', '2.9'); Latest = $false }
        # The tag of a prerelease holds nothing back
        @{ Version = '2.12.0'; Tag = @('v3.0.0-rc.1', 'v2.0.0-preview1.1'); Expected = @('2.12.0', '2.12', '2', 'latest'); Latest = $true }
    ) {
        $root = New-ReleaseRepository -Version $Version -Tag $Tag
        Add-RepositoryCommit $root

        $plan = Get-Plan -Root $root

        $plan.ImageTags | Should-BeCollection $Expected
        $plan.Latest | Should-Be $Latest
    }

    It 'gives a prerelease only its own tag' {
        $root = New-ReleaseRepository -Version '3.0.0-rc.1' -Tag 'v2.11.1'
        Add-RepositoryCommit $root

        $plan = Get-Plan -Root $root

        $plan.Prerelease | Should-BeTrue
        $plan.Latest | Should-BeFalse
        @($plan.ImageTags) | Should-BeCollection @('3.0.0-rc.1')
    }

    It 'writes the section of the version with its heading as the notes' {
        $changelog = @(
            '## Unreleased', '', '## 2.12.0 - 2026-12-27', '### Fixes', '- A fix', '', '## 2.11.1 - 2026-06-18', '- Old')
        $root = New-ReleaseRepository -Changelog $changelog

        $null = Get-Plan -Root $root

        $notes = (Get-Content -LiteralPath (Join-Path $root 'notes.md') -Raw) -replace '\r\n', "`n"
        $notes | Should-BeString "## 2.12.0 - 2026-12-27`n### Fixes`n- A fix`n"
    }

    It 'accepts a changelog without the Unreleased heading and a release branch' {
        $root = New-ReleaseRepository -Changelog '## 2.12.0 - 2026-12-27', '- A fix'

        $plan = Get-Plan -Root $root -Ref 'refs/heads/release/2.12'

        $plan.Version | Should-BeString '2.12.0'
    }

    It 'refuses the ref <_>' -ForEach @(
        'refs/heads/dev/feature', 'refs/heads/rel/2.11.x', 'refs/heads/release', 'refs/tags/v2.12.0', 'refs/heads/mainline'
    ) {
        $root = New-ReleaseRepository

        { Get-Plan -Root $root -Ref $_ } | Should-Throw -ExceptionMessage 'A release starts from main*'
    }

    It 'refuses the version <_>' -ForEach @('2.12', '2.12.0.1', '02.12.0', '2.12.0-rc..1', '2.12.0+build', 'v2.12.0') {
        $root = New-ReleaseRepository -Version $_

        { Get-Plan -Root $root } | Should-Throw -ExceptionMessage '*is not SemVer*'
    }

    It 'refuses a changelog that <Case>' -ForEach @(
        @{ Case = 'has no section of the version'; Lines = @('## 2.11.1 - 2026-06-18', '- Old'); Message = '*has no heading*' }
        @{ Case = 'has no date at the version'; Lines = @('## 2.12.0', '- A fix'); Message = '*has no heading*' }
        @{ Case = 'has an empty section'; Lines = @('## 2.12.0 - 2026-12-27', '### Fixes', ''); Message = '*is empty*' }
        @{
            Case = 'has entries under Unreleased'
            Lines = @('## Unreleased', '- Later', '## 2.12.0 - 2026-12-27', '- A fix')
            Message = "*entries under '## Unreleased'*"
        }
    ) {
        $root = New-ReleaseRepository -Changelog $Lines

        { Get-Plan -Root $root } | Should-Throw -ExceptionMessage $Message
    }

    It 'refuses a tag on another commit' {
        $root = New-ReleaseRepository -Tag 'v2.12.0'
        Add-RepositoryCommit $root

        { Get-Plan -Root $root } | Should-Throw -ExceptionMessage '*is already on commit*'
    }

    It 'accepts the tag on this commit while its release is not published, as when a run is repeated' {
        $root = New-ReleaseRepository -Tag 'v2.12.0'

        $plan = Get-Plan -Root $root -PublishedTag 'v2.11.1'

        $plan.ImageTags | Should-BeCollection @('2.12.0', '2.12', '2', 'latest')
    }

    It 'refuses a published release, also on its own commit' {
        $root = New-ReleaseRepository -Tag 'v2.12.0'

        { Get-Plan -Root $root -PublishedTag 'v2.12.0' } | Should-Throw -ExceptionMessage '*is already published*'
    }

    It 'refuses a shallow clone, whose tags can be missing' {
        $origin = New-ReleaseRepository
        Add-RepositoryCommit $origin
        $clone = Join-Path $TestDrive ([guid]::NewGuid())
        $PSNativeCommandUseErrorActionPreference = $true
        # Git makes a shallow clone only of an address, and Linux takes a path alone for no address
        git clone --quiet --depth 1 ([uri]"file://$origin").AbsoluteUri $clone

        { Get-Plan -Root $clone } | Should-Throw -ExceptionMessage '*whole history*'
    }
}
