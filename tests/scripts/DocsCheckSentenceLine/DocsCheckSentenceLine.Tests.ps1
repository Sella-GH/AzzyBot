#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'DocsCheckMarkdown', 'DocsCheckSentenceLine'

    # The numbers, from 1, of the prose lines
    function script:Get-ProseNumber
    {
        [CmdletBinding()]
        [OutputType([int])]
        param([string[]]$Line)

        $read = Get-DocsCheckProseLine -Document (ConvertTo-DocsCheckDocument -Path 'a.md' -Text ($Line -join "`n"))

        for ($i = 0; $i -lt $read.Prose.Length; $i++) { if ($read.Prose[$i] -and $Line[$i] -ne '') { $i + 1 } }
    }
}

Describe 'Get-DocsCheckProseLine' {
    It 'takes paragraphs, list items and quotes' {
        Get-ProseNumber @('Text', '- item', '1. item', '> quote', '  continued') | Should-BeCollection @(1, 2, 3, 4, 5)
    }

    It 'leaves out <Name>' -ForEach @(
        @{ Name = 'front matter'; Line = '---', 'title: T', '---'; Prose = @() }
        @{ Name = 'fences'; Line = '```', 'code', '```', '~~~~', '```', '~~~~', 'after'; Prose = , 7 }
        @{
            Name = 'fences in a list and a quote'
            Line = '- ```', '  code', '  ```', '> ```', '> code', '> ```', 'after'
            Prose = , 7
        }
        @{ Name = 'indented code'; Line = 'a', '', '    code', '', '    code', 'b'; Prose = 1, 6 }
        @{ Name = 'indented code below a heading'; Line = '# H', '    code', 'b'; Prose = , 3 }
        @{
            Name = 'headings and table rows'
            Line = '# H', '> ## H', '| a |', 'a | b', '---|---', 'c | d', '', 'after'
            Prose = , 8
        }
        @{ Name = 'raw HTML'; Line = '<div>', 'inside', '', 'out', '', '<pre>', '', 'x', '</pre>', 'y'; Prose = 4, 10 }
        @{ Name = 'comments'; Line = '<!--', 'inside', '-->', 'out'; Prose = , 4 }
        @{
            Name = 'lines that hold only a link'
            Line = 'https://example.test/x', '- [a](b.md)', '[r]: x.md', 'see [a](b.md)'
            Prose = , 4
        }
    ) {
        Get-ProseNumber $Line | Should-BeCollection $Prose
    }

    It 'takes <Name> as prose' -ForEach @(
        @{ Name = 'a footnote'; Line = '[^1]: One. Two.' }
        @{ Name = 'prose after a label'; Line = '[Note]: One. Two.' }
        @{ Name = 'prose after a label in a list item'; Line = '- [Note]: Never do this. Ask first.' }
        @{ Name = 'a label before a sentence in parentheses'; Line = '[Note]: See (this one). Then that.' }
        @{ Name = 'a label before a word in quotes'; Line = '[Note]: Write "this". Then that.' }
        @{ Name = 'a label before one word and two others in parentheses'; Line = '[Note]: Use (a) or (b)' }
        @{ Name = 'a label before one word and two others in double quotes'; Line = '[Note]: Write "this", not "that"' }
        @{ Name = 'a label before one word and two others in single quotes'; Line = "[Note]: Say 'a' and never 'b'" }
    ) {
        Get-ProseNumber @($Line) | Should-BeCollection @(1)
    }

    It 'takes a link definition with <Name> as no prose' -ForEach @(
        @{ Name = 'no title'; Line = '[r]: x.md' }
        @{ Name = 'a target in angle brackets'; Line = '[r]: <x y.md>' }
        @{ Name = 'a title in double quotes'; Line = '[r]: x.md "One. Two \"Three\"."' }
        @{ Name = 'a title in single quotes'; Line = '- [r]: x.md ''One. Two.''' }
        @{ Name = 'a title in parentheses'; Line = '[r]: x.md (One. Two.)' }
        @{ Name = 'a title that ends on a later line'; Line = '[r]: x.md "One. Two.' }
        @{ Name = 'a title in parentheses that ends on a later line'; Line = '[r]: x.md (One. Two.' }
    ) {
        Get-ProseNumber @($Line) | Should-BeCollection @()
    }

    It 'takes a line that starts with an inline tag as prose' {
        Get-ProseNumber @('<kbd>Ctrl</kbd> opens the menu. Press it twice.', '', '- <sub>x</sub> y') |
            Should-BeCollection @(1, 3)
    }

    It 'takes a line that starts with a declaration or a processing instruction as no prose' {
        Get-ProseNumber @('<!DOCTYPE html>', '<?xml version="1.0"?>') | Should-BeCollection @()
    }

    It 'keeps a list paragraph that holds indented text prose' {
        Get-ProseNumber @('- item', '', '    continued') | Should-BeCollection @(1, 3)
    }

    It 'covers the line below a waiver with a reason, and only that' {
        $read = Get-DocsCheckProseLine -Document (ConvertTo-DocsCheckDocument -Path 'a.md' -Text "<!-- docs-check: allow-sentences - why -->`nOne. Two.`nThree. Four.")
        $read.Prose | Should-BeCollection @($false, $false, $true)
        $read.Waivers.Count | Should-Be 1
        $read.Waivers[0].Comment | Should-Be 0
        $read.Waivers[0].Line | Should-Be 1
        $read.Waivers[0].IsProse | Should-BeTrue
    }

    It 'accepts the reason after <Separator>' -ForEach @(@{ Separator = ' -' }, @{ Separator = ':' }) {
        $read = Get-DocsCheckProseLine -Document (ConvertTo-DocsCheckDocument -Path 'a.md' -Text "<!-- docs-check: allow-sentences$Separator why -->`nx")
        $read.Waivers.Count | Should-Be 1
    }

    It 'lists a waiver without a reason, and one at the end of the document' {
        $read = Get-DocsCheckProseLine -Document (ConvertTo-DocsCheckDocument -Path 'a.md' -Text "<!-- docs-check: allow-sentences -->`nx`n<!-- docs-check: allow-sentences - why -->")
        $read.Unreasoned | Should-BeCollection @(0)
        $read.Waivers[0].Line | Should-Be -1
    }

    It 'reads no waiver in a fence or in raw HTML' {
        $read = Get-DocsCheckProseLine -Document (ConvertTo-DocsCheckDocument -Path 'a.md' -Text "``````n<!-- docs-check: allow-sentences - why -->`n```````n`n<div>`n<!-- docs-check: allow-sentences - why -->")
        $read.Waivers.Count | Should-Be 0
    }
}
