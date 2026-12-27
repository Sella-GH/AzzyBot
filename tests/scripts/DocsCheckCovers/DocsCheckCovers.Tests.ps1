#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheck', 'DocsCheckMarkdown', 'DocsCheckCovers'
    $script:Files = @('AGENTS.md', 'src/App/Program.cs', 'src/App/.config/tool.json', '.github/workflows/ci.yml')

    function script:Get-CoversFinding
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Covers, [string]$Path = 'docs/200-development/005-build.md', [hashtable]$Override = @{}, [string[]]$Folder = @())

        $text = Get-FrontMatterText (@{ covers = $Covers } + $Override)
        $document = ConvertTo-DocsCheckDocument -Path $Path -Text $text -Folders $Folder

        return Get-DocsCheckCoversFinding -Documents @($document) -Files $script:Files
    }
}

Describe 'Get-DocsCheckCoversFinding' {
    It 'accepts <Covers>' -ForEach @(
        @{ Covers = '[AGENTS.md]' }
        @{ Covers = '[src/**]' }
        @{ Covers = '[src/*/Program.cs, .github/workflows/*.yml]' }
        @{ Covers = '[src/**/*.json]' }
        @{ Covers = '[]' }
    ) {
        @(Get-CoversFinding $Covers) | Should-BeCollection @()
    }

    It 'reports <Covers>, which matches no file' -ForEach @(
        @{ Covers = 'src/Gone.cs' }
        @{ Covers = 'src/Gone/**' }
        @{ Covers = 'agents.md' }
        @{ Covers = 'src/App' }
        @{ Covers = '*.cs' }
    ) {
        $found = Get-CoversFinding "[AGENTS.md, $Covers]"

        "$($found.Path):$($found.Line): [$($found.Rule)] $($found.Message)" |
            Should-BeString "docs/200-development/005-build.md:8: [covers] `"$Covers`" matches no file, so no change asks for a review of this page. Name the file that took its place, or remove the entry"
    }

    It 'reports each entry of its own' {
        @(Get-CoversFinding '[src/a.cs, AGENTS.md, src/b.cs]').Count | Should-Be 2
    }

    It 'leaves out <Case>' -ForEach @(
        @{ Case = 'a general page, whose number ends in 0'; Path = 'docs/000-handbook/340-workflows.md'; Override = @{} }
        @{ Case = 'a template'; Path = 'docs/900-templates/guide.md'; Override = @{} }
        @{ Case = 'a record'; Path = 'docs/600-knowledge/005-move.md'; Override = @{ type = 'history' } }
        @{ Case = 'a file outside the folders of documents'; Path = 'src/README.md'; Override = @{} }
    ) {
        @(Get-CoversFinding '[src/Gone.cs]' -Path $Path -Override $Override) | Should-BeCollection @()
    }

    It 'checks <Path>' -ForEach @(
        @{ Path = 'docs/300-guides/add-a-language.md'; Folder = @() }
        @{ Path = 'docs/400-reference/notes/005-a.md'; Folder = @() }
        @{ Path = 'runbooks/deploy.md'; Folder = @('runbooks') }
    ) {
        @(Get-CoversFinding '[src/Gone.cs]' -Path $Path -Folder $Folder).Count | Should-Be 1
    }

    It 'leaves a covers that is no list to the front matter rule, and a page without one alone' {
        @(Get-CoversFinding 'src/Gone.cs') | Should-BeCollection @()
        $document = ConvertTo-DocsCheckDocument -Path 'docs/300-guides/a.md' -Text (Get-FrontMatterText)
        @(Get-DocsCheckCoversFinding -Documents @($document) -Files $script:Files) | Should-BeCollection @()
    }
}

Describe 'the documentation check' {
    It 'reports an entry that matches no file of the repository' {
        $files = Get-DocsFile @{
            'src/a.cs' = 'x'
            "$script:Guides/a.md" = Get-FrontMatterText @{ covers = '[src/a.cs, src/b.cs]' }
        }
        Get-DocsFindingKey $files | Should-BeString 'docs/300-guides/a.md:8: [covers]'
    }
}
