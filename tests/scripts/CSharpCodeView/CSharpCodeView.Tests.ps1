#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'CSharpCodeView'
}

Describe 'Get-CodeView comments' {
    It 'reads a line comment and nothing for code' {
        $comment = (Get-CodeView -Text "var a = 1; // note`nvar b = 2;").Comment -split "`n"
        $comment[0].Trim() | Should-BeString '// note'
        $comment[1].Trim() | Should-BeEmptyString
    }

    It 'ignores a marker inside a string or a char' {
        $comment = (Get-CodeView -Text 'var url = "http://x"; var c = ''//'';').Comment
        $comment.Trim() | Should-BeEmptyString
    }

    It 'does not end a string at an escaped quote' {
        $comment = (Get-CodeView -Text 'var s = "a\"// b"; // c').Comment
        $comment.Trim() | Should-BeString '// c'
    }

    It 'ignores a marker in a string in the hole of an interpolated string' {
        $comment = (Get-CodeView -Text 'var u = $"{Join("//", a)}{{"; // c').Comment
        $comment.Trim() | Should-BeString '// c'
    }

    It 'blanks a string that starts with a combining mark and finds its semicolon' {
        $mark = [string][char]0x0301
        (Get-CodeView -Text "a(`"$($mark)x;`");").Text | Should-BeString 'a("   ");' -CaseSensitive
        Get-SemicolonOffset -Token "`"a;$mark`"" | Should-BeCollection @(2)
    }

    It 'reads a block comment over several lines' {
        $comment = (Get-CodeView -Text "a /* one`ntwo`nthree */ b").Comment -split "`n"
        $comment[0].Trim() | Should-BeString '/* one'
        $comment[1].Trim() | Should-BeString 'two'
        $comment[2].Trim() | Should-BeString 'three */'
    }

    It 'ignores a marker inside a multi-line verbatim string' {
        $comment = (Get-CodeView -Text "var s = @`"one`n// two`";").Comment
        $comment.Trim() | Should-BeEmptyString
    }

    It 'ignores a marker inside <Name>' -ForEach @(
        @{ Name = 'an interpolated raw string'; Text = 'var s = $"""https://x // kept""";' }
        @{ Name = 'a raw string with two dollars'; Text = 'var s = $$"""{ "a" } // {{b}}""";' }
        @{ Name = 'a raw string of four quotes that holds three'; Text = 'var s = """"a """ // b"""";' }
    ) {
        (Get-CodeView -Text $Text).Comment.Trim() | Should-BeEmptyString
    }

    It 'keeps one line for each line of the text' {
        ((Get-CodeView -Text "a`n`nb").Comment -split "`n").Count | Should-Be 3
    }
}

Describe 'Get-CodeView code' {
    It 'blanks out comments and the inside of strings, keeps the quotes and the length' {
        $text = 'var s = "a;b"; // c;'
        $view = Get-CodeView -Text $text
        $view.Text.Length | Should-Be $text.Length
        $view.Text | Should-NotMatchString 'a;b|c;'
        $view.Text | Should-MatchString '"   "'
    }

    It 'lists the string literals by their offset' {
        $view = Get-CodeView -Text 'x("a"); y("b");'
        @($view.Strings.Keys) | Should-BeCollection @(2, 10)
        $view.Strings[2] | Should-BeString '"a"'
    }
}

Describe 'Get-LineStart and Get-LineNumber' {
    It 'maps an offset to the 1-based line that holds it' {
        $start = @(Get-LineStart -Lines @('ab', 'c', 'def'))
        $start | Should-BeCollection @(0, 3, 5)
        Get-LineNumber -LineStart $start -Offset 0 | Should-Be 1
        Get-LineNumber -LineStart $start -Offset 2 | Should-Be 1
        Get-LineNumber -LineStart $start -Offset 3 | Should-Be 2
        Get-LineNumber -LineStart $start -Offset 6 | Should-Be 3
    }
}

Describe 'Get-SemicolonOffset' {
    It 'finds the semicolons of a string and skips an interpolation hole' {
        Get-SemicolonOffset -Token '"a;b"' | Should-BeCollection @(2)
        Get-SemicolonOffset -Token '$"a{x;y}b;"' | Should-BeCollection @(9)
    }

    It 'takes as many braces for a hole of a raw string as it has dollars' {
        Get-SemicolonOffset -Token '$"""{x;y};"""' | Should-BeCollection @(9)
        $found = @(Get-SemicolonOffset -Token '$$"""{x;}{{y;}};"""')
        $found | Should-BeCollection @(7, 15)
    }

    It 'finds none in a string without a semicolon' {
        @(Get-SemicolonOffset -Token '"ab"').Count | Should-Be 0
    }
}
