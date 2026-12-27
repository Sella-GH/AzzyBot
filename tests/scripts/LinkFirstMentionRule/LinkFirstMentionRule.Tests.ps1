#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionCheck'
}

Describe 'link-first-mention' {
    BeforeAll {
        $script:Files = @{
            'AGENTS.md' = @('# Agents')
            'scripts/Foo.ps1' = @('# script')
            'other.md' = @('# Root other')
            'docs/other.md' = @('# Other')
            'docs/folder/keep.txt' = @('x')
        }
        function script:New-DocRepository
        {
            [CmdletBinding()]
            [OutputType([string])]
            param([string]$Name, [string[]]$Document, [string]$DocPath = 'docs/guide.md')

            $all = $Files.Clone()
            $all[$DocPath] = $Document

            return New-RuleRepository 'link-first-mention' $Name $all
        }
    }

    It 'reports the bare first mention of an existing file and writes the link' {
        $repository = New-DocRepository 'link-bare' @('Run `scripts/Foo.ps1` now.', 'Then `scripts/Foo.ps1` again.')
        $found = Get-Finding $repository
        $found.Count | Should-Be 1
        $found[0].Path | Should-BeString 'docs/guide.md'
        $found[0].Line | Should-Be 1
        $found[0].Message | Should-BeLikeString '*(../scripts/Foo.ps1)*'
    }

    It 'counts a tracked file, and not an ignored one that exists on disk' {
        $repository = New-DocRepository 'link-ignored' @('Run `build/out.json` and `scripts/Foo.ps1`.')
        Set-RepositoryFile $repository '.gitignore' @('build/')
        Set-RepositoryFile $repository 'build/out.json' @('{}')
        git -C $repository add --all
        git -C $repository commit --quiet --message ignore
        Set-RepositoryFile $repository 'docs/guide.md' @('Run `build/out.json` and `scripts/Foo.ps1`.', 'Also `docs/untracked.md`.')
        Set-RepositoryFile $repository 'docs/untracked.md' @('# Untracked')
        $found = Get-Finding $repository @{ All = $true; File = @('docs/guide.md') }
        $found.Count | Should-Be 2
        $found[0].Message | Should-BeLikeString '*(../scripts/Foo.ps1)*'
        $found[1].Message | Should-BeLikeString '*(untracked.md)*'
    }

    It 'resolves a span against the folder of the document before the root' {
        $repository = New-DocRepository 'link-relative' @('See `other.md` and `folder/` and `AGENTS.md`.')
        $found = Get-Finding $repository
        $found.Count | Should-Be 3
        $found[0].Message | Should-BeLikeString '*(other.md)*'
        $found[1].Message | Should-BeLikeString '*(folder)*'
        $found[2].Message | Should-BeLikeString '*(../AGENTS.md)*'
    }

    It 'accepts a first mention that is a link' {
        $repository = New-DocRepository 'link-linked' @('Run [`scripts/Foo.ps1`](../scripts/Foo.ps1) now.', 'Then `scripts/Foo.ps1` again.')
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'accepts a bare mention after a link to the same path with other text' {
        $repository = New-DocRepository 'link-earlier' @('Read the [script](../scripts/Foo.ps1).', 'Run `scripts/Foo.ps1` now.')
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'accepts a code span inside the text of a link to a URL' {
        $repository = New-DocRepository 'link-url' @('Run [`scripts/Foo.ps1`](https://example.test/x) now.', 'Then `scripts/Foo.ps1` again.')
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'ignores headings, fences, front matter, comments, reference definitions and the document itself' {
        $repository = New-DocRepository 'link-skipped' @(
            '---'
            'covers: [`scripts/Foo.ps1`]'
            '---'
            '# The `scripts/Foo.ps1` heading'
            '```powershell'
            '`scripts/Foo.ps1`'
            '```'
            '<!-- `scripts/Foo.ps1` -->'
            '[ref]: ../scripts/Foo.ps1'
            'The guide is `docs/guide.md`.'
        )
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'closes a fence only with a line that has nothing after the marker' {
        $repository = New-DocRepository 'link-nested-fence' @(
            '```text'
            '```csharp'
            '`scripts/Foo.ps1`'
            '```'
            'Run `AGENTS.md` now.'
        )
        Get-Rule $repository | Should-BeCollection @('docs/guide.md:5:link-first-mention')
    }

    It 'ignores spans that are no path of the repository' -ForEach @(
        '`scripts/Missing.ps1`'
        '`scripts/*.ps1`'
        '`scripts/Foo.ps1 -All`'
        '`<scripts>/Foo.ps1`'
        '`https://example.test/scripts/Foo.ps1`'
        '`../scripts/Foo.ps1`'
        '`$root/scripts/Foo.ps1`'
        '`{scripts}/Foo.ps1`'
        '`Foo`'
        '`true`'
    ) {
        $repository = New-DocRepository "link-ignored-$($_.Length)" @("Mentions $_ here.")
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'leaves CHANGELOG.md alone' {
        $repository = New-DocRepository 'link-changelog' @('Changed `scripts/Foo.ps1`.') 'CHANGELOG.md'
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'reports only when the first mention is on a changed line' {
        $repository = New-DocRepository 'link-changed' @('Run `scripts/Foo.ps1` now.')
        Set-RepositoryFile $repository 'docs/guide.md' @('Run `scripts/Foo.ps1` now.', 'Again `scripts/Foo.ps1`.')
        Get-Rule $repository @{} | Should-BeCollection @()
        Set-RepositoryFile $repository 'docs/guide.md' @('Intro `scripts/Foo.ps1` first.', 'Run `scripts/Foo.ps1` now.')
        Get-Rule $repository @{} | Should-BeCollection @('docs/guide.md:1:link-first-mention')
    }
}
