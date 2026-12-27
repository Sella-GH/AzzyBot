#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'BritishSpellingMarkdown'

    # The lines that still hold the word after the extraction, as line numbers
    function script:Get-ProseLine
    {
        [CmdletBinding()]
        [OutputType([int])]
        param([string[]]$Line, [string]$Word = 'color')

        return Get-MarkdownSpellingSpan -RelativePath 'a.md' -Lines $Line |
            Where-Object { $_.Text -match "\b$Word\b" } | ForEach-Object Line
    }
}

Describe 'Get-MarkdownSpellingSpan' {
    It 'leaves out fenced code, also in a list, and indented code' {
        Get-ProseLine @(
            'The color.'
            '```'
            'color'
            '```'
            '- item'
            ''
            '  ~~~text'
            '  color'
            '  ~~~'
            ''
            'Text.'
            ''
            '    color'
        ) | Should-BeCollection @(1)
    }

    It 'leaves out code spans, also over two lines of a paragraph, but no paragraph between two backticks' {
        Get-ProseLine @('A `color` span.') | Should-BeCollection @()
        Get-ProseLine @('A `span over', 'color` two lines.') | Should-BeCollection @()
        Get-ProseLine @('A stray ` tick.', '', 'The color.', '', 'Another ` tick.') | Should-BeCollection @(3)
    }

    It 'leaves out the target of a link and a link text that is its path' {
        Get-ProseLine @('[the notes](notes/color.md)') | Should-BeCollection @()
        Get-ProseLine @(
            '[color](src/color/)', '[./color/](./color/)', '[notes/color-mode.md](notes/color-mode.md#color)'
        ) | Should-BeCollection @()
        Get-ProseLine @('[the color page](notes/mode.md)') | Should-BeCollection @(1)
        Get-ProseLine @('[name]: notes/color.md') | Should-BeCollection @()
        Get-ProseLine @('[the notes][color-reference]') | Should-BeCollection @()
    }

    It 'leaves out the attributes of an HTML tag but the texts for people' {
        Get-ProseLine @('<p align="center">') 'center' | Should-BeCollection @()
        Get-ProseLine @('<img src="a.png" alt="the color">') | Should-BeCollection @(1)
    }

    It 'reads the front matter without the paths of covers and superseded_by' {
        Get-ProseLine @(
            '---'
            'title: The color'
            'covers:'
            '  - src/color/**'
            'superseded_by: color/new.md'
            'summary: A color.'
            '---'
            '# A color'
        ) | Should-BeCollection @(2, 6, 8)
    }

    It 'reads an HTML comment' {
        Get-ProseLine @('<!-- the color -->') | Should-BeCollection @(1)
    }
}
