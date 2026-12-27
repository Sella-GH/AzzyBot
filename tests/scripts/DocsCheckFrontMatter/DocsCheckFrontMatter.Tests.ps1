#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheck', 'DocsCheckMarkdown', 'DocsCheckFrontMatter'
}

Describe 'Get-DocsCheckFrontMatterFinding' {
    It 'reports a document without front matter on line 1' {
        $files = Get-DocsFile @{ "$script:Guides/a.md" = "# Title`n" }
        @(Get-DocsFindingKey $files | Where-Object { $_.EndsWith('[front-matter]') }) | Should-BeString 'docs/300-guides/a.md:1: [front-matter]'
    }

    It 'reports front matter that is not closed' {
        $files = Get-DocsFile @{ "$script:Guides/a.md" = "---`ntitle: Title`n# Title`n" }
        @(Get-DocsFinding $files | Where-Object { $_.Rule -ceq 'front-matter' } | ForEach-Object { $_.Message }) |
            Should-BeString 'front matter is not closed with "---"'
    }

    It 'reports <Text> for <Override>' -ForEach @(
        @{ Override = @{ extra = 'x' }; Text = 'unknown key' }
        @{ Override = @{ audience = '[human, agent]' }; Text = 'audience' }
        @{ Override = @{ audience = '[]' }; Text = 'audience' }
        @{ Override = @{ last_reviewed = '2026-02-30' }; Text = 'real date' }
        @{ Override = @{ last_reviewed = '0099-01-01' }; Text = 'real date' }
        @{ Override = @{ last_reviewed = '[2026-12-01]' }; Text = 'real date' }
        @{ Override = @{ summary = ('x' * 201) }; Text = '201 characters' }
        @{ Override = @{ summary = '[a, b]' }; Text = 'one non-empty line' }
        @{ Override = @{ summary = 'How to set up. Also how to test.' }; Text = 'one sentence' }
        @{ Override = @{ summary = '>' }; Text = 'one non-empty line' }
        @{ Override = @{ title = '[Title]' }; Text = 'title "[Title]" differs from the heading "Title" (line 10)' }
        @{ Override = @{ summary = $null }; Text = 'missing required key "summary"' }
        @{ Override = @{ summary = 'A summary # with a comment.' }; Text = 'no valid YAML scalar' }
        @{ Override = @{ summary = '*Bold* summary.' }; Text = 'no valid YAML scalar' }
    ) {
        $found = @(
            Get-DocsFinding (Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText $Override }) |
                Where-Object { $_.Rule -ceq 'front-matter' }
        )
        @($found | Where-Object { $_.Message.Contains($Text) }).Count |
            Should-BeGreaterThan 0 -Because ($found.Message -join ' | ')
    }

    It 'accepts the optional key covers' {
        Get-DocsFindingKey (Get-DocsFile @{
                "$script:Guides/a.md" = Get-FrontMatterText @{ covers = '[docs/**, docs/README.md]' }
            }) | Should-BeCollection @()
    }

    It 'accepts <Name>' -ForEach @(
        @{ Name = 'a quoted value with a colon'; Summary = '"Facts: the list."' }
        @{ Name = 'a summary of 200 characters'; Summary = ('x' * 200) }
        @{ Name = 'a summary of 200 code points'; Summary = ([char]::ConvertFromUtf32(0x1F600) * 200) }
    ) {
        $files = Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText @{ summary = $Summary } }
        Get-DocsFindingKey $files | Should-BeCollection @()
    }

    It 'words the findings of the values' {
        $files = Get-DocsFile @{
            "$script:Guides/a.md" = Get-FrontMatterText @{
                type = 'story'
                status = 'old'
                audience = '[agent, agent]'
                last_reviewed = '2026-12-11'
                title = 'Other'
            }
        }
        $messages = @(Get-DocsFinding $files | Where-Object { $_.Rule -ceq 'front-matter' } | ForEach-Object { "$($_.Line): $($_.Message)" })
        $messages | Should-BeCollection @(
            '2: title "Other" differs from the heading "Title" (line 10)'
            '3: type "story" is not one of index, guide, runbook, reference, architecture, rules, knowledge, history'
            '5: audience "[agent, agent]" must be [agent], [human] or [agent, human]'
            '6: last_reviewed 2026-12-11 is after today (2026-12-10)'
            '7: status "old" is not one of current, draft, deprecated, superseded'
        )
    }

    It 'words the findings of a list item and of a duplicate key' {
        $files = Get-DocsFile @{ "$script:Guides/a.md" = "---`ntitle: Title`ntype: guide`nsummary: A summary.`naudience: [agent, human]`nlast_reviewed: 2026-12-01`nstatus: current`ncovers: [src/**, a: b]`ncovers: x`nbad line`n---`n`n# Title`n" }
        $messages = @(Get-DocsFinding $files | Where-Object { $_.Rule -ceq 'front-matter' } | ForEach-Object { "$($_.Line): $($_.Message)" })
        $messages | Should-BeCollection @(
            '8: the list item "a: b" of "covers" is no valid YAML scalar. Rephrase it'
            '9: covers must be a list, such as [src/**, scripts/*.ps1]'
            '9: duplicate key "covers"'
            '10: unsupported front matter line "bad line"'
        )
    }

    It 'words the finding of a value with a colon' {
        $files = Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText @{ summary = 'Facts: the list.' } }
        @(Get-DocsFinding $files | ForEach-Object { $_.Message }) | Should-ContainCollection 'the value of "summary" is no valid YAML scalar, because it holds ": " or " #", starts with a YAML indicator or has a quote inside its quotes that is not escaped. Rephrase it'
    }

    It 'compares the title <Title> with the heading <Heading> without its escapes' -ForEach @(
        @{ Title = '''What''''s new'''; Heading = 'What''s new' }
        @{ Title = '"The \"new\" page"'; Heading = 'The "new" page' }
    ) {
        $files = Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText @{ title = $Title } "# $Heading`n`nText.`n" }
        Get-DocsFinding $files | Should-BeCollection @()
    }

    It 'requires a heading of level one for the title' {
        $files = Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText @{} "Text only.`n" }
        @(Get-DocsFinding $files | ForEach-Object { $_.Message }) | Should-ContainCollection 'the document has no "# " heading to match the title'
    }

    It 'asks a template only for the keys' {
        $template = Get-FrontMatterText @{
            title = '<Do one task>'
            type = '<type>'
            summary = '<s>'
            audience = '<a>'
            last_reviewed = 'YYYY'
            status = '<st>'
        }
        $files = Get-DocsFile @{ 'docs/900-templates/guide.md' = $template }
        Get-DocsFindingKey $files | Should-BeCollection @()

        $files['docs/900-templates/guide.md'] = Get-FrontMatterText @{ status = $null; summary = '<s>' }
        Get-DocsFindingKey $files | Should-BeString 'docs/900-templates/guide.md:1: [front-matter]'
    }

    It 'asks a site page for front matter' {
        $files = Get-DocsFile @{ 'docs/site/x.md' = "# X`n" }
        Get-DocsFindingKey $files | Should-BeString 'docs/site/x.md:1: [front-matter]'
    }

    It 'lets a site page carry the DocFX keys and take the heading of its include' {
        $page = Get-FrontMatterText @{ title = 'Lib'; summary = 'Home.'; uid = 'home'; _layout = 'landing' } "[!INCLUDE [Lib](../../src/README.md)]`n"
        $files = Get-DocsFile @{ 'src/README.md' = "# Lib`n"; 'docs/site/index.md' = $page }
        Get-DocsFindingKey $files | Should-BeCollection @()

        $files['src/README.md'] = "# Other`n"
        Get-DocsFindingKey $files | Should-BeString 'docs/site/index.md:2: [front-matter]'
        $files['src/README.md'] = "No heading.`n"
        Get-DocsFindingKey $files | Should-BeString 'docs/site/index.md:2: [front-matter]'
    }

    It 'keeps the DocFX keys and the include heading to docs/site/' {
        Get-DocsFindingKey (Get-DocsFile @{
                "$script:Guides/a.md" = Get-FrontMatterText @{ _layout = 'landing'; uid = 'a' }
            }) | Should-BeCollection @('docs/300-guides/a.md:8: [front-matter]', 'docs/300-guides/a.md:9: [front-matter]')
        $include = Get-FrontMatterText @{ title = 'Lib' } "[!INCLUDE [Lib](../../src/README.md)]`n"
        Get-DocsFindingKey (Get-DocsFile @{ 'src/README.md' = "# Lib`n"; "$script:Guides/a.md" = $include }) |
            Should-BeString 'docs/300-guides/a.md:2: [front-matter]'
    }

    It 'accepts the type <Type>' -ForEach @(@{ Type = 'knowledge' }, @{ Type = 'history' }) {
        Get-DocsFindingKey (Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText @{ type = $Type } }) |
            Should-BeCollection @()
    }

    It 'requires covers to be a list' {
        $found = Get-DocsFinding (Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText @{ covers = 'src/**' } })
        $found.Message | Should-BeString 'covers must be a list, such as [src/**, scripts/*.ps1]'
    }

    It 'accepts status superseded with superseded_by naming a file from the root' {
        $files = Get-DocsFile @{
            "$script:Guides/a.md" = Get-FrontMatterText @{ status = 'superseded'; superseded_by = 'docs/300-guides/b.md' }
            "$script:Guides/b.md" = Get-FrontMatterText
        }
        Get-DocsFindingKey $files | Should-BeCollection @()
    }

    It 'reports superseded without superseded_by on the status line' {
        $found = Get-DocsFinding (Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText @{ status = 'superseded' } })
        $found | ForEach-Object { "$($_.Line): $($_.Message)" } | Should-BeString '7: status superseded needs the key superseded_by'
    }

    It 'reports superseded_by with the status <Status>' -ForEach @(
        @{ Status = 'current' }, @{ Status = 'deprecated' }, @{ Status = 'draft' }
    ) {
        $found = Get-DocsFinding (Get-DocsFile @{
                "$script:Guides/a.md" = Get-FrontMatterText @{ status = $Status; superseded_by = 'docs/300-guides/a.md' }
            })
        $found.Message | Should-BeString 'superseded_by is allowed only with the status superseded'
    }

    It 'reports superseded_by <Value>' -ForEach @(
        @{ Value = 'docs/300-guides/nope.md' }
        @{ Value = 'Docs/300-guides/a.md' }
        @{ Value = 'docs/300-guides/A.md' }
        @{ Value = 'docs/300-guides' }
        @{ Value = 'a.md' }
        @{ Value = '/docs/300-guides/a.md' }
        @{ Value = '[docs/300-guides/a.md]' }
    ) {
        $found = Get-DocsFinding (Get-DocsFile @{
                "$script:Guides/a.md" = Get-FrontMatterText @{ status = 'superseded'; superseded_by = $Value }
            })
        $found.Message | Should-BeLikeString 'superseded_by "*" is not the path of a file from the repository root (the letter case counts)'
    }

    It 'allows no front matter in <Name> and does not ask for it' -ForEach @(
        @{ Name = 'AGENTS.md' }
        @{ Name = 'README.md' }
        @{ Name = 'CHANGELOG.md' }
        @{ Name = 'CLAUDE.md' }
        @{ Name = 'SECURITY.md' }
        @{ Name = 'CONTRIBUTING.md' }
        @{ Name = 'CONTRIBUTORS.md' }
        @{ Name = 'CODE_OF_CONDUCT.md' }
        @{ Name = 'NOTES.md' }
    ) {
        Get-DocsFindingKey (Get-DocsFile @{ $Name = "# Plain`n" }) | Should-BeCollection @()
        Get-DocsFindingKey (Get-DocsFile @{ $Name = Get-FrontMatterText }) | Should-BeString "${Name}:1: [front-matter]"
    }

    It 'allows front matter in a document of a folder other than docs/' {
        Get-DocsFindingKey (Get-DocsFile @{ '.github/ISSUE_TEMPLATE/bug.md' = Get-FrontMatterText }) |
            Should-BeCollection @()
    }
}
