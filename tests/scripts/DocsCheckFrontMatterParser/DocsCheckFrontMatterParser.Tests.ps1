#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheckFrontMatterParser', 'DocsCheckMarkdown'
}

Describe 'Read-DocsCheckFrontMatter' {
    BeforeAll {
        function script:Read-Text
        {
            [CmdletBinding()]
            [OutputType([pscustomobject])]
            param([string]$Text)

            return Read-DocsCheckFrontMatter (ConvertTo-DocsCheckDocument -Path 'docs/a.md' -Text $Text)
        }
    }

    It 'reads every item of a list longer than a line of prose may be' {
        $list = (1..60 | ForEach-Object { "src/area-$_/**" }) -join ', '
        $document = ConvertTo-DocsCheckDocument -Path 'docs/a.md' -Text "---`ncovers: [$list]`n---`n"
        (Read-DocsCheckFrontMatter $document).Entries['covers'].Items | Should-BeCollection -Count 60
    }

    It 'keeps an empty list and a one-item list as lists' {
        $entries = (Read-Text "---`na: []`nb: [x]`nc: x`n---`n").Entries
        $entries['a'].IsList | Should-BeTrue
        $entries['a'].Items.Count | Should-Be 0
        $entries['b'].IsList | Should-BeTrue
        $entries['b'].Items.Count | Should-Be 1
        $entries['b'].Items[0] | Should-BeString 'x'
        $entries['c'].IsList | Should-BeFalse
        $entries['c'].Value | Should-BeString 'x'
    }

    It 'unquotes values and items and keeps the raw text and the line' {
        $entries = (Read-Text "---`na: `"x y`"`nb: ['p', `"q`"]`n---`n").Entries
        $entries['a'].Value | Should-BeString 'x y'
        $entries['a'].Raw | Should-BeString '"x y"'
        $entries['a'].Line | Should-Be 2
        $entries['b'].Items | Should-BeCollection @('p', 'q')
    }

    It 'unescapes the quote that is doubled in single quotes, and the quote and backslash after a backslash in double quotes' {
        $text = @'
---
a: 'What''s new'
b: "A \"quoted\" C:\\x \n"
c: ['it''s', "a \" b"]
d: What''s
---

'@
        $entries = (Read-Text $text.ReplaceLineEndings("`n")).Entries
        $entries['a'].Value | Should-BeString 'What''s new' -CaseSensitive
        $entries['a'].Raw | Should-BeString '''What''''s new''' -CaseSensitive
        $entries['b'].Value | Should-BeString 'A "quoted" C:\x \n' -CaseSensitive
        $entries['c'].Items | Should-BeCollection @('it''s', 'a " b')
        $entries['d'].Value | Should-BeString 'What''''s' -CaseSensitive
    }

    It 'splits the list <List> into its items' -ForEach @(
        @{ List = '["a, b", ''c, d'', e]'; Items = 'a, b', 'c, d', 'e' }
        @{ List = '[don''t, a "b, c]'; Items = 'don''t', 'a "b', 'c' }
        @{ List = '[a, , b,]'; Items = 'a', '', 'b', '' }
        @{ List = '["a \", b", c]'; Items = 'a ", b', 'c' }
    ) {
        (Read-Text "---`nk: $List`n---`n").Entries['k'].Items | Should-BeCollection $Items
    }

    It 'keeps the first position and the last value of a repeated key, and the keys are case-sensitive' {
        $parsed = Read-Text "---`nk: one`nm: two`nk: three`nK: four`n---`n"
        @($parsed.Entries.Keys) | Should-BeCollection @('k', 'm', 'K')
        $parsed.Entries['k'].Value | Should-BeString 'three'
        $parsed.Problems.Count | Should-Be 1
        $parsed.Problems[0].Line | Should-Be 4
    }

    It 'reports <Count> problem(s) for the quoted value <Value>' -ForEach @(
        @{ Value = '''What the client''s options do.'''; Count = 1 }
        @{ Value = '"a " b"'; Count = 1 }
        @{ Value = '''a'' b'''; Count = 1 }
        @{ Value = '''it''''s: # fine'''; Count = 0 }
        @{ Value = '"a \" b: # c"'; Count = 0 }
    ) {
        (Read-Text "---`nsummary: $Value`n---`n").Problems.Count | Should-Be $Count
    }

    It 'skips blank lines and comments and reads a key without a value as empty' {
        $entries = (Read-Text "---`n`n# note`nk:`nm: x`n---`n").Entries
        $entries['k'].Value | Should-BeEmptyString
        $entries['m'].Value | Should-BeString 'x'
    }

    It 'has none for a document without closed front matter' {
        Get-DocsCheckFrontMatter (ConvertTo-DocsCheckDocument -Path 'a.md' -Text "---`nk: v`n") | Should-BeNull
        Get-DocsCheckFrontMatter (ConvertTo-DocsCheckDocument -Path 'a.md' -Text '# T') | Should-BeNull
    }
}

Describe 'Test-DocsCheckRecord' {
    It 'tells which document is a record' {
        $record = ConvertTo-DocsCheckDocument -Path 'docs/a.md' -Text (Get-FrontMatterText @{ type = 'history' })
        Test-DocsCheckRecord $record | Should-BeTrue
        Test-DocsCheckRecord (ConvertTo-DocsCheckDocument -Path 'docs/a.md' -Text (Get-FrontMatterText)) |
            Should-BeFalse
        Test-DocsCheckRecord (ConvertTo-DocsCheckDocument -Path 'a.md' -Text (Get-FrontMatterText @{ type = 'history' })) |
            Should-BeFalse
    }

    It 'knows a record in a further folder of documents' {
        $text = Get-FrontMatterText @{ type = 'history' }
        Test-DocsCheckRecord (ConvertTo-DocsCheckDocument -Path 'guides/a.md' -Text $text -Folders 'guides') | Should-BeTrue
        Test-DocsCheckRecord (ConvertTo-DocsCheckDocument -Path 'guides/a.md' -Text $text) | Should-BeFalse
    }
}
