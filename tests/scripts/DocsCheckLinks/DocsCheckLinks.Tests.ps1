#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheck', 'DocsCheckLinks', 'DocsCheckMarkdown'
}

Describe 'Get-DocsCheckLinkFinding' {
    It 'finds anchors, numbered duplicates and explicit anchors, and ignores fences' {
        $body = (@(
                '# Title', '', '## Same', '', '## Same', '', '## Same', '', "$($script:Fence)md", '## Hidden',
                $script:Fence, '', '<a id="Explicit"></a>', ''
            ) -join "`n")
        $ok = Get-DocsFile @{
            "$script:Guides/b.md" = Get-FrontMatterText @{} "# Title`n`n[1](a.md#same) [2](a.md#same-1) [3](a.md#same-2) [4](a.md#explicit) [5](#title)`n"
            "$script:Guides/a.md" = Get-FrontMatterText @{} $body
        }
        Get-DocsFindingKey $ok | Should-BeCollection @()

        $ok["$script:Guides/b.md"] = Get-FrontMatterText @{} "# Title`n`n[1](a.md#same-3) [2](a.md#hidden) [3](#nope) [4](missing.md)`n"
        Get-DocsFindingKey $ok |
            Should-BeCollection @(
                'docs/300-guides/b.md:12: [links]', 'docs/300-guides/b.md:12: [links]',
                'docs/300-guides/b.md:12: [links]', 'docs/300-guides/b.md:12: [links]'
            )
    }

    It 'checks the links and images in HTML' {
        $body = "# Title`n`n<a href=`"missing.md`">x</a> <img alt=`"y`" src='missing.png'> <a href=`"https://example.test`">z</a> <a href=`"#title`">t</a> ``<a href=`"code.md`">``  <a id=`"b`"></a>`n"
        $messages = @(
            Get-DocsFinding (Get-DocsFile @{ "$script:Guides/b.md" = Get-FrontMatterText @{} $body }) |
                ForEach-Object { $_.Message }
        )
        $messages | Should-BeCollection @('link target "missing.md" does not exist (the letter case counts)', 'link target "missing.png" does not exist (the letter case counts)')
    }

    It 'reads an address in HTML up to the quotation mark that opened it' {
        $files = Get-DocsFile @{ "$script:Guides/b.md" = Get-FrontMatterText @{} "# Title`n`n<a href=`"owner's.md`">x</a> <img data-src=`"lazy.png`" src='a`"b.png'>`n" }
        @(Get-DocsFinding $files | ForEach-Object { $_.Message }) |
            Should-BeCollection @('link target "a"b.png" does not exist (the letter case counts)', 'link target "owner''s.md" does not exist (the letter case counts)')
    }

    It 'words each finding' {
        $files = Get-DocsFile @{ "$script:Guides/b.md" = Get-FrontMatterText @{} "# Title`n`n[1](a.md#nope%20x) [2](missing.md?x=1) [3](../../../out.md)`n" }
        $messages = @(Get-DocsFinding $files | ForEach-Object { $_.Message })
        $messages |
            Should-BeCollection @(
                'anchor "#nope x" not found in docs/300-guides/a.md', 'link "../../../out.md" leaves the repository',
                'link target "missing.md?x=1" does not exist (the letter case counts)'
            )
    }

    It 'handles schemes, placeholders, code, encoding, folders and definitions' {
        $body = (@(
                '# Title'
                ''
                '[web](https://example.test/x) [mail](mailto:a@b.test) [x](xref:Foo) [p](<link>)'
                '`[code](nothing.md)`'
                $script:Fence
                '[fenced](nothing.md)'
                $script:Fence
                '[space](<with space.md>) [enc](with%20space.md) [dir](../../docs/) ![img](a.md)'
                '[ref]: a.md'
                '[ref2]: missing.md'
                ''
            ) -join "`n")
        $files = Get-DocsFile @{
            "$script:Guides/with space.md" = Get-FrontMatterText
            "$script:Guides/b.md" = Get-FrontMatterText @{} $body
        }
        Get-DocsFindingKey $files | Should-BeString 'docs/300-guides/b.md:19: [links]'
    }

    It 'checks root files and ignores anchors into files that are not Markdown' {
        $files = Get-DocsFile @{
            'README.md' = "# Hi`n`n[ok](docs/300-guides/a.md) [src](src/x.cs#L3) [bad](docs/zzz.md)`n"
            'src/x.cs' = 'class X {}'
        }
        Get-DocsFindingKey $files | Should-BeString 'README.md:3: [links]'
    }

    It 'reports a target with the wrong letter case on every file system' {
        $files = Get-DocsFile @{ 'README.md' = "# Hi`n`n[ok](docs/300-guides/a.md) [case](Docs/300-guides/a.md)`n" }
        Get-DocsFindingKey $files | Should-BeString 'README.md:3: [links]'
    }

    It 'reads the anchors of a Markdown file that is not among the documents' {
        $files = Get-DocsFile @{
            'README.md' = "# Hi`n`n[a](docs/site/_site/x.md#there) [b](docs/site/_site/x.md#gone)`n"
            'docs/site/_site/x.md' = "$($script:EmDash)`n# There`n"
        }
        Get-DocsFinding $files | ForEach-Object { "$($_.Path):$($_.Line): $($_.Message)" } | Should-BeString 'README.md:3: anchor "#gone" not found in docs/site/_site/x.md'
    }
}

Describe 'Get-DocsCheckLinkTarget' {
    It 'takes the definition first, then the inline links with an optional title' {
        Get-DocsCheckLinkTarget '[a]: x.md "[b](y.md) ![c](<z w.md>) [d](q.md ''t'')"' |
            Should-BeCollection @('x.md', 'y.md', '<z w.md>', 'q.md')
    }

    It 'reads <Line> as a definition of <Target>' -ForEach @(
        @{ Line = '[a]: docs/x.md'; Target = 'docs/x.md' }
        @{ Line = '[a]: x.md "Title"'; Target = 'x.md' }
        @{ Line = '[a]: <x w.md> ''Title'''; Target = '<x w.md>' }
        @{ Line = '[a]: x.md (Title)'; Target = 'x.md' }
    ) {
        Get-DocsCheckLinkTarget $Line | Should-BeString $Target
    }

    It 'reads no definition in <Line>' -ForEach @(
        @{ Line = '[^1]: Measured on 2026-12-01.' }
        @{ Line = '[^1]: Measured' }
        @{ Line = '[Note]: Never do this.' }
    ) {
        Get-DocsCheckLinkTarget $Line | Should-BeCollection @()
    }

    It 'takes no link from <Name> of a document' -ForEach @(
        @{ Name = 'a fence behind a block quote'; Line = '> ```', '> [a](gone.md)', '> ```' }
        @{ Name = 'a fence in a list item'; Line = '- ```', '  [a](gone.md)', '  ```' }
        @{ Name = 'indented code'; Line = 'a', '', '    [a](gone.md)' }
    ) {
        Get-DocsCheckLink (ConvertTo-DocsCheckDocument -Path 'a.md' -Text (@($Line) -join "`n")) |
            Should-BeCollection @()
    }

    It 'reads the links below a fence in <Name>' -ForEach @(
        @{ Name = 'a list item'; Line = '- ```', '  code', '  ```' }
        @{ Name = 'a numbered item'; Line = '1. ```sh', '   code', '   ```' }
        @{ Name = 'a block quote'; Line = '> ```', '> code', '> ```' }
    ) {
        $text = (@($Line) + '' + '[a](gone.md)') -join "`n"
        $link = Get-DocsCheckLink (ConvertTo-DocsCheckDocument -Path 'a.md' -Text $text)
        $link.Target | Should-BeString 'gone.md'
        $link.Line | Should-Be 5
    }

    It 'takes no link from inline code or from a line without a closing bracket' {
        Get-DocsCheckLinkTarget '`[a](x.md)` text' | Should-BeCollection @()
        Get-DocsCheckLinkTarget 'text (x.md)' | Should-BeCollection @()
    }

    It 'allows at most three spaces before a definition' {
        Get-DocsCheckLinkTarget '    [a]: x.md' | Should-BeCollection @()
        Get-DocsCheckLinkTarget '   [a]: x.md' | Should-BeString 'x.md'
    }
}

Describe 'Resolve-DocsCheckTarget' {
    It 'skips a scheme, an empty target and a placeholder' {
        foreach ($target in 'https://x.test', 'mailto:a@b.test', 'C:foo', '', '  ', '<link>', '<Do one task>', '<>',
            '#tab/bash', '#tab/powershell')
        {
            (Resolve-DocsCheckTarget 'docs/a.md' $target).Skip | Should-BeTrue -Because $target
        }
    }

    It 'resolves against the folder of the document and keeps a trailing slash' {
        (Resolve-DocsCheckTarget 'docs/b.md' 'a.md').File | Should-BeString 'docs/a.md'
        (Resolve-DocsCheckTarget 'docs/b.md' '../docs/').File | Should-BeString 'docs/'
        (Resolve-DocsCheckTarget 'docs/b.md' './x//y/./z.md').File | Should-BeString 'docs/x/y/z.md'
        (Resolve-DocsCheckTarget 'docs/b.md' '../src/a/../b.cs').File | Should-BeString 'src/b.cs'
        (Resolve-DocsCheckTarget 'docs/b.md' '/src/x.cs').File | Should-BeString 'src/x.cs'
        (Resolve-DocsCheckTarget 'docs/b.md' '<with space.md>').File | Should-BeString 'docs/with space.md'
    }

    It 'gives . as an empty file and ./ for a folder that resolves to the root' {
        (Resolve-DocsCheckTarget 'README.md' '.').File | Should-BeEmptyString
        (Resolve-DocsCheckTarget 'README.md' '/').File | Should-BeEmptyString
        (Resolve-DocsCheckTarget 'README.md' './').File | Should-BeString './'
        (Resolve-DocsCheckTarget 'docs/b.md' '..').File | Should-BeEmptyString
        (Resolve-DocsCheckTarget 'docs/b.md' '../').File | Should-BeString './'
    }

    It 'leaves the repository with a leading ..' {
        (Resolve-DocsCheckTarget 'docs/b.md' '../../x.md').File | Should-BeNull
        (Resolve-DocsCheckTarget 'docs/b.md' '../../x.md').Skip | Should-BeFalse
        (Resolve-DocsCheckTarget 'README.md' '../x.md').File | Should-BeNull
        (Resolve-DocsCheckTarget 'docs/b.md' '../..').File | Should-BeNull
    }

    It 'keeps a file whose name starts with two dots' {
        (Resolve-DocsCheckTarget 'README.md' '..x.md').File | Should-BeString '..x.md'
    }

    It 'uses the document itself for an anchor alone and splits the anchor and the query' {
        $own = Resolve-DocsCheckTarget 'docs/b.md' '#top'
        $own.File | Should-BeString 'docs/b.md'
        $own.Anchor | Should-BeString 'top'
        $query = Resolve-DocsCheckTarget 'docs/b.md' 'a.md?x=1#t?q'
        $query.File | Should-BeString 'docs/a.md'
        $query.Anchor | Should-BeString 't?q'
        (Resolve-DocsCheckTarget 'docs/b.md' 'a.md').Anchor | Should-BeNull
        (Resolve-DocsCheckTarget 'docs/b.md' 'a.md#').Anchor | Should-BeEmptyString
    }

    It 'decodes percent escapes as UTF-8 and keeps a malformed escape as it is' {
        (Resolve-DocsCheckTarget 'docs/b.md' 'with%20space.md#a%C3%A4').File | Should-BeString 'docs/with space.md'
        (Resolve-DocsCheckTarget 'docs/b.md' 'with%20space.md#a%C3%A4').Anchor | Should-BeString "a$([char]0x00E4)"
        (Resolve-DocsCheckTarget 'docs/b.md' '%zz%20.md').File | Should-BeString 'docs/%zz .md'
        (Resolve-DocsCheckTarget 'docs/b.md' '100%.md').File | Should-BeString 'docs/100%.md'
        (Resolve-DocsCheckTarget 'docs/b.md' '%C3%28.md').File | Should-BeString 'docs/%C3(.md'
    }
}

Describe 'Test-DocsCheckPathExact' {
    BeforeAll {
        $script:Tree = New-DocsRepository @{ 'docs/a.md' = 'x'; 'docs/.hidden/y.md' = 'x' }
        $cache = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.HashSet[string]]]::new(
            [System.StringComparer]::Ordinal)
        $script:Cache = $cache
    }

    It 'accepts a file, a folder, a trailing slash, the root and a hidden folder' {
        foreach ($path in 'docs/a.md', 'docs', 'docs/', '', './', 'docs/.hidden/y.md')
        {
            Test-DocsCheckPathExact $script:Tree $path $script:Cache | Should-BeTrue -Because $path
        }
    }

    It 'refuses a missing path and a path with another letter case' {
        foreach ($path in 'docs/b.md', 'Docs/a.md', 'docs/A.md', 'docs/a.md/x')
        {
            Test-DocsCheckPathExact $script:Tree $path $script:Cache | Should-BeFalse -Because $path
        }
    }
}
