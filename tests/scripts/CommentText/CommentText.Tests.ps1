#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'CommentText'
}

Describe 'Get-CommentExtension' {
    It 'gives <Extension> for <Path>' -ForEach @(
        @{ Path = 'src/A.CS'; Extension = '.cs' }
        @{ Path = 'web/a.tsx'; Extension = '.tsx' }
        @{ Path = 'Views/Main.axaml'; Extension = '.axaml' }
        @{ Path = '.editorconfig'; Extension = '.editorconfig' }
        @{ Path = '.githooks/pre-commit'; Extension = '.sh' }
    ) {
        Get-CommentExtension -RelativePath $Path | Should-BeString $Extension -CaseSensitive
    }

    It 'gives nothing for <_>' -ForEach 'README.md', 'bin/tool', 'logo.png', 'xgithooks/pre-commit' {
        Get-CommentExtension -RelativePath $_ | Should-BeNull
    }
}

Describe 'Get-CommentText' {
    It 'reads a line comment of a TypeScript file and nothing for code' {
        $text = @(Get-CommentText -Lines @('var a = 1; // note', 'var b = 2;') -Extension '.ts')
        $text[0] | Should-BeString ' note'
        $text[1] | Should-BeNull
    }

    It 'ignores a marker inside a string' {
        $text = @(Get-CommentText -Lines @('var url = "http://x"; var c = ''//'';') -Extension '.ts')
        $text[0] | Should-BeNull
    }

    It 'does not end a string at an escaped quote' {
        $text = @(Get-CommentText -Lines @('var s = "a\"// b"; // c') -Extension '.ts')
        $text[0] | Should-BeString ' c'
    }

    It 'reads a block comment over several lines' {
        $text = @(Get-CommentText -Lines @('a /* one', 'two', 'three */ b') -Extension '.ts')
        $text[0] | Should-BeString ' one'
        $text[1] | Should-BeString 'two'
        $text[2] | Should-BeString 'three '
    }

    It 'reads a hash comment of a script only after whitespace or at the start' {
        $text = @(Get-CommentText -Lines @('# first', 'echo a#b', 'echo c # d') -Extension '.sh')
        $text[0] | Should-BeString ' first'
        $text[1] | Should-BeNull
        $text[2] | Should-BeString ' d'
    }

    It 'reads a block comment of PowerShell' {
        $text = @(Get-CommentText -Lines @('<#', 'text', '#>') -Extension '.ps1')
        $text[1] | Should-BeString 'text'
    }

    It 'reads an HTML comment of a XAML file' {
        $text = @(Get-CommentText -Lines @('<A><!-- note --></A>') -Extension '.xaml')
        $text[0] | Should-BeString ' note '
    }

    It 'reads an HTML comment after an apostrophe in the text of a <_> file' -ForEach '.xaml', '.axaml', '.vue' {
        $text = @(Get-CommentText -Lines @('<A>Don''t</A> <!-- note -->') -Extension $_)
        $text[0] | Should-BeString ' note '
    }

    It 'reads an MSBuild comment without reading a quote in the text around it' {
        $text = @(Get-CommentText -Lines @('<A>It''s</A> <!-- note -->', '<B Value="x" />') -Extension '.props')
        $text[0] | Should-BeString ' note '
        $text[1] | Should-BeNull
    }

    It 'reads a # comment of an EditorConfig file, a TOML file and an ignore file' -ForEach @(
        '.editorconfig', '.toml', '.gitignore', '.psd1'
    ) {
        $text = @(Get-CommentText -Lines @('key = value # note', '# whole line') -Extension $_)
        $text[0] | Should-BeString ' note'
        $text[1] | Should-BeString ' whole line'
    }

    It 'reads no line of a PowerShell here-string as a comment' {
        $text = @(Get-CommentText -Lines @('$a = @"', '# no', '<# no #>', '"@ # yes') -Extension '.ps1')
        $text[1] | Should-BeNull
        $text[2] | Should-BeNull
        $text[3] | Should-BeString ' yes' -CaseSensitive
    }

    It 'reads a comment in the code of a PowerShell string' {
        $text = @(Get-CommentText -Lines @('$a = "$( 1 # note', ')"') -Extension '.ps1')
        $text[0] | Should-BeString ' note' -CaseSensitive
    }

    It 'reads the comments of a PowerShell file that does not parse' {
        $text = @(Get-CommentText -Lines @('function { # one', '<# two') -Extension '.ps1')
        $text[0] | Should-BeString ' one' -CaseSensitive
        $text[1] | Should-BeString ' two' -CaseSensitive
    }

    It 'counts no line at a lone carriage return of a PowerShell file' {
        $text = @(Get-CommentText -Lines @("`$a = 1`r`r # one", '# two') -Extension '.ps1')
        $text | Should-BeCollection @(' one', ' two')
    }

    It 'joins two PowerShell comments of one line' {
        $text = @(Get-CommentText -Lines @('<# a #> 1 # b') -Extension '.ps1')
        $text[0] | Should-BeString ' a  b' -CaseSensitive
    }

    It 'opens no YAML string at an apostrophe after a letter' {
        $text = @(Get-CommentText -Lines @('name: Check the author''s text # note') -Extension '.yml')
        $text[0] | Should-BeString ' note' -CaseSensitive
    }

    It 'treats a backtick string of TypeScript as a string' {
        $text = @(Get-CommentText -Lines @('const a = `// x`; // y') -Extension '.ts')
        $text[0] | Should-BeString ' y'
    }

    It 'finds no comment in a file type it does not know' {
        $text = @(Get-CommentText -Lines @('// not a comment') -Extension '.txt')
        $text[0] | Should-BeNull
    }

    It 'keeps one entry per line, also for no line' {
        $three = @(Get-CommentText -Lines @('a', '', 'b') -Extension '.ts')
        $three.Count | Should-Be 3
        $none = @(Get-CommentText -Lines @() -Extension '.ts')
        $none.Count | Should-Be 0
    }
}

Describe 'Get-CommentText in the other languages' {
    It 'reads <Text> of <Line> in a <Extension> file' -ForEach @(
        @{ Extension = '.tsx'; Line = 'a // note'; Text = ' note' }
        @{ Extension = '.cpp'; Line = 'int a = 1; // note'; Text = ' note' }
        @{ Extension = '.hpp'; Line = '/** note */ int a;'; Text = '* note ' }
        @{ Extension = '.cpp'; Line = 'auto a = "\"// b"; // note'; Text = ' note' }
        @{ Extension = '.cpp'; Line = 'auto a = R"x(")// b)x"; // note'; Text = ' note' }
        @{ Extension = '.cpp'; Line = 'auto a = 5''000; // note'; Text = ' note' }
        @{ Extension = '.cpp'; Line = 'auto a = 0xFF''FFull + u8''"''; // note'; Text = ' note' }
        @{ Extension = '.css'; Line = 'a // b /* note */'; Text = ' note ' }
        @{ Extension = '.uss'; Line = '/* note */'; Text = ' note ' }
        @{ Extension = '.scss'; Line = 'a; // note'; Text = ' note' }
        @{ Extension = '.sql'; Line = "SELECT '--' -- note"; Text = ' note' }
        @{ Extension = '.py'; Line = 'a = "#"# note'; Text = ' note' }
        @{ Extension = '.uxml'; Line = '<A><!-- note --></A>'; Text = ' note ' }
        @{ Extension = '.env'; Line = 'A=it''s # note'; Text = ' note' }
    ) {
        @(Get-CommentText -Lines @($Line) -Extension $Extension)[0] | Should-BeString $Text -CaseSensitive
    }

    It 'reads no line of a raw string of C++ and the comment after it' {
        $text = @(Get-CommentText -Lines @('auto a = R"(one', '// no', '/* no )" ;', 'int b; // yes') -Extension '.cpp')
        $text[0] | Should-BeNull
        $text[1] | Should-BeNull
        $text[2] | Should-BeNull
        $text[3] | Should-BeString ' yes' -CaseSensitive
    }

    It 'reads a Python docstring over lines and no line of a string' {
        $text = @(
            Get-CommentText -Lines @(
                'def f():', '    """One', '    two', '    """', '    x = """', '    # no', '    """  # yes'
            ) -Extension '.py'
        )
        $text[1] | Should-BeString 'One' -CaseSensitive
        $text[2] | Should-BeString '    two' -CaseSensitive
        $text[5] | Should-BeNull
        $text[6] | Should-BeString ' yes' -CaseSensitive
    }

    It 'does not take a string after a docstring for a docstring' {
        $text = @(
            Get-CommentText -Lines @('def f():', '    """Doc."""', '    g(', '        """no""",', '    )') -Extension '.py'
        )
        $text[1] | Should-BeString 'Doc.' -CaseSensitive
        $text[3] | Should-BeNull
    }
}
