#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'BritishSpellingSpan'
}

Describe 'New-SpellingSpan' {
    It 'returns one span for each line that is not blank, with its number' {
        $span = @(New-SpellingSpan -Text "one`n`n  `nfour" -LineNumber 5 -Kind comment)

        $span.Line | Should-BeCollection @(5, 8)
        $span.Text | Should-BeCollection @('one', 'four')
        $span.Kind | Should-BeCollection @('comment', 'comment')
        $span.Hyphenated | Should-BeCollection @($false, $false)
    }
}

Describe 'Clear-SpellingCodeSpan' {
    It 'blanks what stands between backticks and keeps the length and the lines' {
        Clear-SpellingCodeSpan -Text "a ``b`nc`` d" | Should-Be "a   `n   d"
    }
}

Describe 'Clear-SpellingPattern' {
    It 'blanks every match' {
        Clear-SpellingPattern -Text 'a1b2' -Pattern ([regex]'\d') | Should-Be 'a b '
    }
}
