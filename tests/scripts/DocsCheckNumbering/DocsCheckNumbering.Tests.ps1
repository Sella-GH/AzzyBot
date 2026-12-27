#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheck'

    function script:Get-NumberingFinding
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$Paths, [hashtable]$Extra = @{})

        $files = Get-DocsFile $Extra
        foreach ($name in $Paths)
        {
            $files[$name] = Get-FrontMatterText
        }

        return Get-DocsFinding $files | Where-Object { $_.Rule -ceq 'numbering' } | ForEach-Object { "$($_.Path):$($_.Line): $($_.Message)" }
    }
}

Describe 'numbering of folders' {
    It 'accepts the fixed names and another number with any name' {
        Get-NumberingFinding @(
            'docs/000-handbook/010-a.md', 'docs/100-architecture/010-a.md', 'docs/200-development/010-a.md',
            'docs/400-reference/010-a.md', 'docs/500-operations/010-a.md', 'docs/600-knowledge/010-a.md',
            'docs/800-plans/x.md', 'docs/900-templates/x.md', 'docs/700-anything-goes/010-a.md'
        ) | Should-BeCollection @()
    }

    It 'reports a known number with another name, once, on its first document' {
        Get-NumberingFinding @('docs/100-stuff/010-a.md', 'docs/100-stuff/020-b.md') | Should-BeString 'docs/100-stuff/010-a.md:1: the folder docs/100-stuff must be named 100-architecture, the number 100 is fixed'
    }

    It 'reports the folder name <Name>' -ForEach @(
        @{ Name = 'guides' }, @{ Name = '10-architecture' }, @{ Name = '700-Upper' }, @{ Name = '700_under' },
        @{ Name = '0700-long' }
    ) {
        Get-NumberingFinding @("docs/$Name/010-a.md") | Should-BeString "docs/$Name/010-a.md:1: the folder docs/$Name is not named NNN-name (three digits, then lower-case words with hyphens)"
    }

    It 'reports a file directly in docs/' {
        Get-NumberingFinding @('docs/a.md') | Should-BeString 'docs/a.md:1: a document belongs in a numbered folder of docs/, and only README.md lies directly in docs/'
    }

    It 'leaves docs/site/ and documents outside docs/ alone' {
        Get-NumberingFinding @('docs/site/a.md', 'docs/site/deep/b.md') | Should-BeCollection @()
        Get-NumberingFinding @() @{ 'src/x.md' = "# X`n" } | Should-BeCollection @()
    }
}

Describe 'numbering of pages' {
    It 'reports the page name <Name>, at any depth' -ForEach @(
        @{ Name = 'a.md' }, @{ Name = '10-a.md' }, @{ Name = '010-A.md' }, @{ Name = '010_a.md' },
        @{ Name = 'deep/a.md' }
    ) {
        Get-NumberingFinding @("docs/200-development/$Name") | Should-BeString "docs/200-development/${Name}:1: the page is not named NNN-name.md (three digits, then lower-case words with hyphens)"
    }

    It 'reports two pages of a folder with one number, on the second' {
        Get-NumberingFinding @('docs/200-development/010-a.md', 'docs/200-development/010-b.md') | Should-BeString 'docs/200-development/010-b.md:1: the number 010 is also that of docs/200-development/010-a.md'
    }

    It 'allows one number in two folders' {
        Get-NumberingFinding @(
            'docs/200-development/010-a.md', 'docs/200-development/deep/010-b.md', 'docs/400-reference/010-c.md'
        ) | Should-BeCollection @()
    }

    It 'asks no number of README.md, of 300-guides, 800-plans and 900-templates' {
        Get-NumberingFinding @(
            'docs/200-development/README.md', 'docs/300-guides/x.md', 'docs/300-guides/010-y.md',
            'docs/300-guides/010-z.md', 'docs/800-plans/deep/x.md', 'docs/900-templates/x.md'
        ) | Should-BeCollection @()
    }

    It 'asks none of the globs of documentation.unnumbered' {
        $configuration = @{ 'scripts/checks.json' = '{ "documentation": { "unnumbered": ["docs/200-development/free-*.md"] } }' }
        Get-NumberingFinding @('docs/200-development/free-x.md', 'docs/200-development/other.md') $configuration |
            Should-BeString 'docs/200-development/other.md:1: the page is not named NNN-name.md (three digits, then lower-case words with hyphens)'
    }
}
