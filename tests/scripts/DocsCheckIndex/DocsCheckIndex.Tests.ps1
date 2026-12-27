#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheck', 'DocsCheckIndex', 'DocsCheckMarkdown'

    function script:Get-TextDocument
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Path, [hashtable]$Override = @{}, [string]$Body = "# Title`n")

        return ConvertTo-DocsCheckDocument -Path $Path -Text (Get-FrontMatterText $Override $Body)
    }
}

Describe 'Get-DocsCheckIndexText' {
    It 'groups by folder in ordinal order, with a second level heading made of the folder name' {
        $text = Get-DocsCheckIndexText @(
            Get-TextDocument 'docs/site/x.md'
            Get-TextDocument 'docs/000-handbook/010-a.md' @{ title = 'A' }
            Get-TextDocument 'docs/700-two-words/010-b.md' @{ title = 'B' }
        )
        $text | Should-BeString (@(
                '## Handbook'
                ''
                '| Document | Summary |'
                '|---|---|'
                '| [A](000-handbook/010-a.md) | A summary. |'
                ''
                '## Two words'
                ''
                '| Document | Summary |'
                '|---|---|'
                '| [B](700-two-words/010-b.md) | A summary. |'
                ''
                '## Site'
                ''
                '| Document | Summary |'
                '|---|---|'
                '| [Title](site/x.md) | A summary. |'
            ) -join "`n") -CaseSensitive
    }

    It 'orders by path, and in <Folder> the pages without a number by title after the numbered ones' -ForEach @(
        @{ Folder = '300-guides' }, @{ Folder = 'site' }
    ) {
        $rows = (Get-DocsCheckIndexText @(
                Get-TextDocument "docs/$Folder/a.md" @{ title = 'Zebra' }
                Get-TextDocument "docs/$Folder/b.md" @{ title = 'Apple' }
                Get-TextDocument "docs/$Folder/020-d.md" @{ title = 'Delta' }
                Get-TextDocument "docs/$Folder/010-z.md" @{ title = 'Yak' }
            )).Split("`n") | Select-Object -Skip 4
        $rows | ForEach-Object { $_.Split('(')[1].Split(')')[0] } |
            Should-BeCollection @("$Folder/010-z.md", "$Folder/020-d.md", "$Folder/b.md", "$Folder/a.md")
    }

    It 'escapes bars, encodes spaces and parentheses, and marks the statuses' {
        $text = Get-DocsCheckIndexText @(
            Get-TextDocument 'docs/200-development/010 a(1).md' @{ title = 'A | B'; summary = 'x | y'; status = 'deprecated' }
            Get-TextDocument 'docs/200-development/020-b.md' @{ status = 'superseded' }
            Get-TextDocument 'docs/200-development/030-c.md' @{ status = 'draft' }
        )
        $text | Should-MatchString ([regex]::Escape('| [A \| B](200-development/010%20a%281%29.md) (deprecated) | x \| y |'))
        $text | Should-MatchString ([regex]::Escape('(200-development/020-b.md) (superseded) |'))
        $text | Should-MatchString ([regex]::Escape('(200-development/030-c.md) (draft) |'))
    }

    It 'leaves out a document without a <Key>' -ForEach @(@{ Key = 'title' }, @{ Key = 'type' }, @{ Key = 'summary' }) {
        Get-DocsCheckIndexText @(Get-TextDocument 'docs/200-development/010-a.md' @{ $Key = $null }) |
            Should-BeEmptyString
    }

    It 'leaves out docs/README.md, a file directly in docs/ and a file outside it' {
        Get-DocsCheckIndexText @(
            (Get-TextDocument 'docs/README.md'), (Get-TextDocument 'docs/a.md'), (Get-TextDocument 'other/x/a.md')
        ) | Should-BeEmptyString
    }

    It 'lists a further folder behind those of docs/, by title, with links that lead out of docs/' {
        $page = { param($path, $title) ConvertTo-DocsCheckDocument -Path $path -Text (Get-FrontMatterText @{ title = $title }) -Folders 'guides' }
        $text = Get-DocsCheckIndexText @(
            & $page 'guides/a.md' 'Zebra'
            & $page 'guides/deep/b.md' 'Apple'
            & $page 'docs/site/x.md' 'Site page'
        )
        $text | Should-BeString (@(
                '## Site'
                ''
                '| Document | Summary |'
                '|---|---|'
                '| [Site page](site/x.md) | A summary. |'
                ''
                '## Guides'
                ''
                '| Document | Summary |'
                '|---|---|'
                '| [Apple](../guides/deep/b.md) | A summary. |'
                '| [Zebra](../guides/a.md) | A summary. |'
            ) -join "`n") -CaseSensitive
    }

    It 'names a template with placeholders by its file name and says that it is one' {
        $template = @{ title = '<Do one task>'; summary = '<One sentence.>' }
        $text = Get-DocsCheckIndexText @(Get-TextDocument 'docs/900-templates/how-to.md' $template "# <Do one task>`n")
        $text | Should-MatchString ([regex]::Escape('| [How to](900-templates/how-to.md) | Template for a new how to page. |'))
    }

    It 'takes the heading of a template whose title alone is a placeholder, and keeps a real summary' {
        $text = Get-DocsCheckIndexText @(
            Get-TextDocument 'docs/900-templates/guide.md' @{ title = '<t>'; summary = 'A real one.' } "# Guide page`n"
        )
        $text | Should-MatchString ([regex]::Escape('| [Guide page](900-templates/guide.md) | A real one. |'))
    }
}

Describe 'Get-DocsCheckIndexFinding' {
    It 'accepts the generated text, also with CRLF' {
        $files = Get-CleanFile
        Get-DocsFindingKey $files -KeepIndex | Should-BeCollection @()
        $files['docs/README.md'] = $files['docs/README.md'].Replace("`n", "`r`n")
        Get-DocsFindingKey $files -KeepIndex | Should-BeCollection @()
    }

    It 'reports an index that is out of date and names the command and the documents' {
        $files = Get-DocsFile @{ "$script:Guides/b.md" = Get-FrontMatterText @{ title = 'Second' } "# Second`n" }
        $found = Get-DocsFinding $files -KeepIndex
        $found | ForEach-Object { "$($_.Path):$($_.Line): [$($_.Rule)]" } | Should-BeString 'docs/README.md:12: [index]'
        $found[0].Message | Should-BeString 'the index is out of date, run pwsh scripts/Test-Documentation.ps1 -WriteIndex (missing: 300-guides/b.md)'
    }

    It 'names changed and surplus rows' {
        $files = Get-DocsFile @{ 'docs/README.md' = Get-IndexText "## Guides`n`n| Document | Summary |`n|---|---|`n| [Title](300-guides/a.md) | Old. |`n| [X](300-guides/x.md) | X. |" }
        (Get-DocsFinding $files -KeepIndex | Where-Object { $_.Rule -ceq 'index' }).Message | Should-BeLikeString '*(changed: 300-guides/a.md, no longer listed: 300-guides/x.md)'
    }

    It 'names at most three documents of a kind' {
        $extra = @{}
        foreach ($name in 'b', 'c', 'd', 'e', 'f')
        {
            $extra["$script:Guides/$name.md"] = Get-FrontMatterText
        }
        (Get-DocsFinding (Get-DocsFile $extra) -KeepIndex).Message | Should-BeLikeString '*(missing: 300-guides/b.md, 300-guides/c.md, 300-guides/d.md and 2 more)'
    }

    It 'says when only the layout differs' {
        $files = Get-CleanFile
        $files['docs/README.md'] = $files['docs/README.md'].Replace("## Guides`n`n", "## Guides`n")
        (Get-DocsFinding $files -KeepIndex).Message | Should-BeLikeString '*(the headings, the order or the blank lines differ)'
    }

    It 'reports <Name>' -ForEach @(
        @{ Name = 'no markers'; Body = "# Index`n" }
        @{ Name = 'no end marker'; Body = "# Index`n`n<!-- docs-index:start -->`n" }
        @{ Name = 'the end first'; Body = "# Index`n`n<!-- docs-index:end -->`n<!-- docs-index:start -->`n" }
        @{ Name = 'markers in a fence'; Body = "# Index`n`n``````md`n<!-- docs-index:start -->`n<!-- docs-index:end -->`n```````n" }
        @{ Name = 'markers in a line'; Body = "# Index`n`n<!-- docs-index:start --> <!-- docs-index:end -->`n" }
    ) {
        $files = Get-DocsFile @{
            'docs/README.md' = Get-FrontMatterText @{ title = 'Index'; type = 'index'; summary = 'Index.' } $Body
        }
        (Get-DocsFinding $files -KeepIndex | Where-Object { $_.Rule -ceq 'index' }).Message | Should-BeString 'the index needs the lines <!-- docs-index:start --> and <!-- docs-index:end -->, each on its own line and in that order'
    }

    It 'reports a missing docs/README.md only when documents exist' {
        $files = Get-DocsFile
        $files.Remove('docs/README.md')
        Get-DocsFindingKey $files | Should-BeString 'docs/README.md:1: [index]'
        (Get-DocsFinding $files)[0].Message | Should-BeString 'docs/README.md is missing'
        Get-DocsFindingKey @{ 'NOTES.md' = "# N`n" } | Should-BeCollection @()
    }

    It 'does not check an excluded index' {
        $files = Get-DocsFile @{ 'docs/README.md' = "# Own`n"; 'scripts/checks.json' = '{ "documentation": { "exclude": ["docs/README.md"] } }' }
        Get-DocsFindingKey $files | Should-BeCollection @()
    }
}

Describe 'Write-DocsCheckIndex' {
    It 'writes the block with <Name> and leaves the other bytes' -ForEach @(
        @{ Name = 'LF'; Ending = "`n"; Mark = '' }
        @{ Name = 'CRLF'; Ending = "`r`n"; Mark = '' }
        @{ Name = 'CRLF and a byte order mark'; Ending = "`r`n"; Mark = [string][char]0xFEFF }
    ) {
        $index = $Mark + (Get-IndexText "stale`nrows").Replace("`n", $Ending) + "Text after.$Ending"
        $root = New-DocsRepository @{ 'docs/README.md' = $index; "$script:Guides/a.md" = Get-FrontMatterText }
        (Invoke-DocsCheck -Root $root -WriteIndex).Output | Should-BeString 'docs-check: docs/README.md written'
        $expected = $Mark + (Get-CleanFile)['docs/README.md'].Replace("`n", $Ending) + "Text after.$Ending"
        [System.Text.Encoding]::UTF8.GetString([System.IO.File]::ReadAllBytes((Join-Path $root 'docs/README.md'))) |
            Should-BeString $expected -CaseSensitive
        (Get-DocsCheckResult -Root $root -Today $script:Today).Findings | Should-BeCollection @()
    }

    It 'writes an empty block when there is nothing to list' {
        $root = New-DocsRepository @{ 'docs/README.md' = Get-IndexText 'stale' }
        $null = Invoke-DocsCheck -Root $root -WriteIndex
        [System.IO.File]::ReadAllText((Join-Path $root 'docs/README.md')) |
            Should-BeString (Get-IndexText) -CaseSensitive
    }

    It 'throws for a file without markers' {
        $root = New-DocsRepository @{ 'docs/README.md' = "# Index`n" }
        { Invoke-DocsCheck -Root $root -WriteIndex } | Should-Throw -ExceptionMessage 'docs/README.md needs the lines*'
    }
}
