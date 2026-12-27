#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheck', 'DocsCheckSentenceRule'

    $script:Front = "---`ntitle: T`ntype: guide`nsummary: S. T.`naudience: [agent]`nlast_reviewed: 2026-01-01`nstatus: current`n---`n"
    $script:Before = @'
# Title. Two.

One. Two.
- Item one. Item two.
  - Nested one. Nested two.
> Quote one. Quote two.
| A. B | C. D |
```
Code. Two.
```
Last. One.
'@.ReplaceLineEndings("`n")
    $script:After = @'
# Title. Two.

One.
Two.
- Item one.
  Item two.
  - Nested one.
    Nested two.
> Quote one.
> Quote two.
| A. B | C. D |
```
Code. Two.
```
Last.
One.
'@.ReplaceLineEndings("`n")
}

Describe 'the sentences rule' {
    It 'reports a line of prose with more than one sentence, with <Name>' -ForEach @(
        @{ Name = 'LF'; Ending = "`n" }, @{ Name = 'CRLF'; Ending = "`r`n" }
    ) {
        $files = Get-DocsFile @{ 'NOTES.md' = "# T`n`nOne. Two. Three.`n- Fine.`n".Replace("`n", $Ending) }
        $found = Get-DocsFinding $files
        $found | ForEach-Object { "$($_.Path):$($_.Line): [$($_.Rule)] $($_.Message)" } | Should-BeString 'NOTES.md:3: [sentences] the line holds 3 sentences, put each on its own line'
    }

    It 'reports a second sentence that starts with code, and none in a table or a fence' {
        $files = Get-DocsFile @{ 'NOTES.md' = "# T`n`n| A. ``b`` | C. 5 |`n|---|---|`n| D. ``e`` | f |`n`n```````nG. 5`n```````n`nOne. ``two`` follows.`n" }
        Get-DocsFindingKey $files | Should-BeString 'NOTES.md:11: [sentences]'
    }

    It 'accepts a waiver with a reason' {
        Get-DocsFindingKey (Get-DocsFile @{
                'NOTES.md' = "# T`n`n<!-- docs-check: allow-sentences - a quotation -->`nOne. Two.`n"
            }) | Should-BeCollection @()
    }

    It 'reports a waiver without a reason, which waives nothing' {
        $found = Get-DocsFinding (Get-DocsFile @{ 'NOTES.md' = "# T`n`n<!-- docs-check: allow-sentences -->`nOne. Two.`n" })
        $found | ForEach-Object { "$($_.Line): $($_.Message)" } | Should-BeCollection @(
            '3: the waiver names no reason and waives nothing, write <!-- docs-check: allow-sentences - <reason> -->'
            '4: the line holds 2 sentences, put each on its own line'
        )
    }

    It 'reports a waiver that is not needed above <Name>' -ForEach @(
        @{ Name = 'one sentence'; Below = 'One.' }
        @{ Name = 'a heading'; Below = '## A. B.' }
        @{ Name = 'nothing'; Below = '' }
    ) {
        $found = Get-DocsFinding (Get-DocsFile @{ 'NOTES.md' = "# T`n`n<!-- docs-check: allow-sentences - why -->`n$Below" })
        $found | ForEach-Object { "$($_.Line): $($_.Message)" } | Should-BeString '3: the waiver is not needed, the line below it holds no second sentence, remove the comment'
    }

    It 'skips a record and its waivers' {
        $files = Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText @{ type = 'history' } "# Title`n`n<!-- docs-check: allow-sentences -->`nOne. Two.`n" }
        Get-DocsFindingKey $files | Should-BeCollection @()
    }
}

Describe 'Repair-DocsCheckSentence' {
    It 'rewrites the prose only, keeps <Name> and is idempotent' -ForEach @(
        @{ Name = 'LF'; Ending = "`n"; Mark = ''; Last = "`n" }
        @{ Name = 'CRLF'; Ending = "`r`n"; Mark = ''; Last = "`r`n" }
        @{ Name = 'a byte order mark and no final line break'; Ending = "`r`n"; Mark = [string][char]0xFEFF; Last = '' }
    ) {
        $root = New-DocsRepository @{
            'docs/a.md' = $Mark + ($script:Front + $script:Before).Replace("`n", $Ending) + $Last
        }
        $first = Repair-DocsCheckSentence -Root $root -Paths @('docs/a.md')
        $first.Lines | Should-Be 5
        $first.Files | Should-Be 1
        $text = $Mark + ($script:Front + $script:After).Replace("`n", $Ending) + $Last
        $expected = [System.Text.Encoding]::UTF8.GetBytes($text)
        [System.IO.File]::ReadAllBytes((Join-Path $root 'docs/a.md')) | Should-BeCollection ([object[]]$expected)
        (Repair-DocsCheckSentence -Root $root -Paths @('docs/a.md')).Lines | Should-Be 0
    }

    It 'gives a new line the ending of the line that it comes from' {
        $root = New-DocsRepository @{ 'a.md' = "A one. B two.`nC one. D two.`r`nEnd." }
        $null = Repair-DocsCheckSentence -Root $root -Paths @('a.md')
        [System.IO.File]::ReadAllText((Join-Path $root 'a.md')) |
            Should-BeString "A one.`nB two.`nC one.`r`nD two.`r`nEnd." -CaseSensitive
    }

    It 'leaves a record, a waived line and code alone' {
        $record = Get-FrontMatterText @{ type = 'history' } "# Title`n`nOne. Two.`n"
        $waived = "<!-- docs-check: allow-sentences - why -->`nOne. Two.`n`n    Code. Two.`n"
        $root = New-DocsRepository @{ 'docs/r.md' = $record; 'w.md' = $waived }
        $done = Repair-DocsCheckSentence -Root $root -Paths @('docs/r.md', 'w.md')
        $done.Lines | Should-Be 0
        [System.IO.File]::ReadAllText((Join-Path $root 'docs/r.md')) | Should-BeString $record -CaseSensitive
        [System.IO.File]::ReadAllText((Join-Path $root 'w.md')) | Should-BeString $waived -CaseSensitive
    }

    It 'throws for a file that is not UTF-8 instead of damaging it' {
        $root = New-DocsRepository @{}
        $bytes = [byte[]]([System.Text.Encoding]::UTF8.GetBytes('One two. Three four. ') + 0xFF)
        [System.IO.File]::WriteAllBytes((Join-Path $root 'a.md'), $bytes)
        $refused = { Repair-DocsCheckSentence -Root $root -Paths @('a.md') } | Should-Throw -ExceptionMessage 'a.md is not valid UTF-8: *'
        $refused.Exception.InnerException | Should-NotBeNull
        [System.IO.File]::ReadAllBytes((Join-Path $root 'a.md')) | Should-BeCollection ([object[]]$bytes)
    }
}
