#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'DocsCheckLineKind'
}

Describe 'Get-DocsCheckLineKind' {
    It 'marks front matter, code and text, and the lines of raw HTML' {
        $kind = Get-DocsCheckLineKind -Lines @('---', '---', '```', '```', '<div>', 'x') -BodyStart 2
        $kind.Kind | Should-BeCollection @('fm', 'fm', 'fence', 'fence', 'text', 'text')
        $kind.Html | Should-BeCollection @($false, $false, $false, $false, $true, $true)
    }

    It 'reads a fence below <Name>' -ForEach @(
        @{ Name = 'a comment mark that no line closes'; Line = 'Write <!-- to start a comment.', '', '```', 'x', '```', 'after' }
        @{ Name = 'such a mark in a list item'; Line = '- Write <!-- to start a comment.', '', '```', 'x', '```', 'after' }
        @{ Name = 'such a mark and no blank line'; Line = 'Text', 'Write <!-- to start a comment.', '```', 'x', '```', 'after' }
    ) {
        (Get-DocsCheckLineKind -Lines $Line).Kind | Should-BeCollection @('text', 'text', 'fence', 'fence', 'fence', 'text')
    }

    It 'reads no fence in a comment that opens <Name>' -ForEach @(
        @{ Name = 'a block'; Line = '<!--', '', '```', '-->', 'after' }
        @{ Name = 'a list item'; Line = '- <!--', '', '  ```', '  -->', 'after' }
        @{ Name = 'an indented block'; Line = '  <!-- a', '', '  ```', '  -->', 'after' }
    ) {
        (Get-DocsCheckLineKind -Lines $Line).Kind | Should-BeCollection @('text', 'text', 'text', 'text', 'text')
    }

    It 'reads a fence of <Name> in a nested list item' -ForEach @(
        @{ Name = 'backticks'; Run = '```' }, @{ Name = 'tildes'; Run = '~~~' }
    ) {
        $line = '- a', '  - b', '', "    $Run", '    x', '', "    $Run", '', '    continued', 'after'
        (Get-DocsCheckLineKind -Lines $line).Kind |
            Should-BeCollection @('text', 'text', 'text', 'fence', 'fence', 'fence', 'fence', 'text', 'text', 'text')
    }

    It 'reads a fence in a list item that ends a paragraph with an unclosed comment mark' {
        $line = 'Write <!-- to start a comment.', '- ```text', '  x', '  ```', '', 'after'
        (Get-DocsCheckLineKind -Lines $line).Kind | Should-BeCollection @('text', 'fence', 'fence', 'fence', 'text', 'text')
    }

    It 'reads the text of an item below a run of backticks that is indented code of the item' {
        $line = '- a', '', '      ```', '', '  text of the item', 'after'
        (Get-DocsCheckLineKind -Lines $line).Kind[4, 5] | Should-BeCollection @('text', 'text')
    }

    It 'ends a fence that a tab indents at a line without indentation' {
        $line = '- item', '', "`t``````sh", "`tdotnet build", '', '## Heading', 'Text'
        (Get-DocsCheckLineKind -Lines $line).Kind |
            Should-BeCollection @('text', 'text', 'fence', 'fence', 'fence', 'text', 'text')
    }

    It 'takes a line that a tab indents into the fence of a nested item' {
        $line = '  - b', '      ```', "`tx", '      ```', '    after'
        (Get-DocsCheckLineKind -Lines $line).Kind | Should-BeCollection @('text', 'fence', 'fence', 'fence', 'text')
    }

    It 'ends an unclosed fence at the next item: <Name>' -ForEach @(
        @{
            Name = 'a fence on a line of its own'
            Line = '- a', '  - b', '', '    ~~~', '    x', '  - c'
            Kind = 'text', 'text', 'text', 'fence', 'fence', 'text'
        }
        @{
            Name = 'a fence behind the marker'
            Line = '- a', '  - ~~~', '    x', '  - c'
            Kind = 'text', 'fence', 'fence', 'text'
        }
        @{
            Name = 'a fence three levels deep'
            Line = '- a', '  - b', '    - c', '', '      ~~~', '      x', '    - d'
            Kind = 'text', 'text', 'text', 'text', 'fence', 'fence', 'text'
        }
        @{
            Name = 'a fence of the outer item below an inner one'
            Line = '1. a', '   - b', '', '    ~~~', '    x', '  after'
            Kind = 'text', 'text', 'text', 'fence', 'fence', 'text'
        }
        @{
            Name = 'a fence below another fence of the item'
            Line = '1.  ~~~', '    x', '    ~~~', '    ~~~', '    y', '1.  c'
            Kind = 'fence', 'fence', 'fence', 'fence', 'fence', 'text'
        }
        @{ Name = 'a fence behind a marker and a tab'; Line = "-`t~~~", "`tx", '  after'; Kind = 'fence', 'fence', 'text' }
    ) {
        (Get-DocsCheckLineKind -Lines $Line).Kind | Should-BeCollection $Kind
    }

    It 'reads indented code of an item that shows a fence up to the text of the item' {
        $line = '- a', '', '      ```', '      x', '      ```', '      y', '  text of the item'
        (Get-DocsCheckLineKind -Lines $line).Kind |
            Should-BeCollection @('text', 'text', 'fence', 'fence', 'fence', 'fence', 'text')
    }

    It 'reads a run that is indented too far below a paragraph as text of the paragraph' {
        $line = '- a', '      ```', '  b'
        (Get-DocsCheckLineKind -Lines $line).Kind | Should-BeCollection @('text', 'text', 'text')
    }

    It 'closes the fence of an item at its own indentation and not at a deeper run' {
        $line = '- ```text', '              ```', '  x', '  ```', '', 'after'
        (Get-DocsCheckLineKind -Lines $line).Kind | Should-BeCollection @('fence', 'fence', 'fence', 'fence', 'text', 'text')
    }

    It 'reads <Name>' -ForEach @(
        @{
            Name = 'a fence in a quote behind a marker'
            Line = '- > ```', '  > x', '  > ```', '> a quote of its own'
            Kind = 'fence', 'fence', 'fence', 'text'
        }
        @{
            Name = 'a fence behind the marker of a nested item'
            Line = '- a', '  - b', '', '    - ```sh', '      x', '      ```', '', '      prose'
            Kind = 'text', 'text', 'text', 'fence', 'fence', 'fence', 'text', 'text'
        }
        @{
            Name = 'a closing run three spaces deeper than the text of the item'
            Line = '- a', '', '  ```', '  x', '     ```', '', 'after'
            Kind = 'text', 'text', 'fence', 'fence', 'fence', 'text', 'text'
        }
        @{
            Name = 'an unclosed fence of an item up to the end of the item'
            Line = '- a', '', '  ```', '  x', 'after'
            Kind = 'text', 'text', 'fence', 'fence', 'text'
        }
        @{
            Name = 'indented code below a fence that ends the list'
            Line = '- a', '', '~~~', 'x', '~~~', '', '    ~~~', '  b'
            Kind = 'text', 'text', 'fence', 'fence', 'fence', 'text', 'fence', 'text'
        }
        @{
            Name = 'a run below the first line of indented code of an item'
            Line = '- a', '', '      x', '      ```', '      y', '      ```'
            Kind = 'text', 'text', 'fence', 'fence', 'fence', 'fence'
        }
        @{
            Name = 'an item below a second paragraph of the item as text'
            Line = '- a', '', '  b', '', '    - c'
            Kind = 'text', 'text', 'text', 'text', 'text'
        }
        @{
            Name = 'a fence that is indented more than the paragraph above it'
            Line = '- a', '', '  b', '    ```sh', '    x', '    ```'
            Kind = 'text', 'text', 'text', 'fence', 'fence', 'fence'
        }
        @{
            Name = 'indented code below a second paragraph of the item'
            Line = '- a', '', '  b', '', '      x', '  c'
            Kind = 'text', 'text', 'text', 'text', 'fence', 'text'
        }
        @{
            Name = 'indented code below a heading in an item'
            Line = '- a', '', '  ## b', '      x', '', '  c'
            Kind = 'text', 'text', 'text', 'fence', 'fence', 'text'
        }
        @{
            Name = 'the text of an item below a fence in a quote of the item'
            Line = '- a', '', '  > ```', '  > ```', '', '     b'
            Kind = 'text', 'text', 'fence', 'fence', 'text', 'text'
        }
        @{
            Name = 'indented code below a heading in a quote or behind a list marker'
            Line = '> # h', '    a', '', '- # h', '', '      b'
            Kind = 'text', 'fence', 'text', 'text', 'text', 'fence'
        }
        @{
            Name = 'an indented number sign in a paragraph as text'
            Line = 'a', '    # b', '    c', '', '- a', '', '  b', '      # c', '      d'
            Kind = 'text', 'text', 'text', 'text', 'text', 'text', 'text', 'text', 'text'
        }
        @{
            Name = 'indented code below a list that a code block shows'
            Line = '````md', '- ```sh', '  x', '````', '', '   - a', '', '    b'
            Kind = 'fence', 'fence', 'fence', 'fence', 'text', 'text', 'text', 'fence'
        }
        @{
            Name = 'a code span at the start of a line as text'
            Line = '```x``` is a span.', '', '- a', '', '  ```x``` is one too.', 'after'
            Kind = 'text', 'text', 'text', 'text', 'text', 'text'
        }
    ) {
        (Get-DocsCheckLineKind -Lines $Line).Kind | Should-BeCollection $Kind
    }

    It 'reads a long list item without searching it again for every line' {
        # The calls of the search are counted, because a time depends on what else the computer does
        $script:Calls = 0
        Mock -ModuleName DocsCheckLineKind Get-IndentationWidth {
            $script:Calls++
            $Text.Length - $Text.TrimStart().Length
        }
        $calls = foreach ($count in 50, 100)
        {
            $script:Calls = 0
            $line = @('- a') + @(1..$count | ForEach-Object { '', "  Paragraph $_.", '', '      code' })
            $kind = (Get-DocsCheckLineKind -Lines $line).Kind
            $kind[-3, -1] | Should-BeCollection @('text', 'fence')
            $script:Calls
        }

        $calls[0] | Should-BeGreaterThan 50
        # An item of twice the length takes twice the calls, and a search from the start each time would take four times as many
        $calls[1] | Should-BeLessThan ($calls[0] * 2.5)
    }
}
