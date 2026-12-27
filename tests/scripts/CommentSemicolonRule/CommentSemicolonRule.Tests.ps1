#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionFinding', 'CommentText', 'CSharpCodeView', 'CommentSemicolonRule'

    function script:Get-Line
    {
        [CmdletBinding()]
        [OutputType([int])]
        param([string]$Path, [string[]]$Line)

        return Find-CommentSemicolonFinding -Lines $Line -RelativePath $Path | ForEach-Object { $_.Line }
    }
}

Describe 'comment-semicolon in C# files' {
    It 'reports <Name>' -ForEach @(
        @{ Name = 'a line comment'; Line = @('var a = 1;', '// One; two.'); Expected = @(2) }
        @{ Name = 'a line comment after code'; Line = @('var a = 1; // One; two.'); Expected = @(1) }
        @{ Name = 'an XML documentation'; Line = @('/// <summary>', '/// One; two.', '/// </summary>'); Expected = @(2) }
        @{
            Name = 'a block comment on the line of its semicolon'
            Line = @('/*', ' One', ' two; three', '*/')
            Expected = @(3)
        }
        @{ Name = 'the reason of a pragma'; Line = @('#pragma warning disable S5332 // One; two.'); Expected = @(1) }
        @{ Name = 'a semicolon next to an entity'; Line = @('/// A &lt;b&gt; one; two.'); Expected = @(1) }
        @{ Name = 'a semicolon after a code element'; Line = @('/// The <c>x</c> one; two.'); Expected = @(1) }
        @{
            Name = 'the Justification of a suppression'
            Line = @('[SuppressMessage("Design", "CA1000", Justification = "One; two.")]')
            Expected = @(1)
        }
        @{
            Name = 'a Justification on the next line'
            Line = @('[SuppressMessage("Design", "CA1000",', '    Justification = "One; two.")]')
            Expected = @(2)
        }
        @{
            Name = 'a Justification as a verbatim string'
            Line = @('[SuppressMessage("Design", "CA1000", Justification = @"One', 'two; three")]')
            Expected = @(2)
        }
        @{
            Name = 'a later part of a joined Justification'
            Line = @('[SuppressMessage("Design", "CA1000", Justification = "One, " +', '    "two; three.")]')
            Expected = @(2)
        }
        @{ Name = 'one line once'; Line = @('// One; two; three.'); Expected = @(1) }
    ) {
        Get-Line 'src/Example.Library/A.cs' $Line | Should-BeCollection $Expected
    }

    It 'leaves <Name> alone' -ForEach @(
        @{ Name = 'a statement terminator'; Line = @('var a = 1; // One, two.') }
        @{ Name = 'a semicolon in a string'; Line = @('var a = "One; two.";') }
        @{ Name = 'a comment marker in a string'; Line = @('var a = "http://x/;y";') }
        @{ Name = 'a comment marker in a raw string'; Line = @('var a = """', '// One; two.', '""";') }
        @{ Name = 'a comment marker in a verbatim string'; Line = @('var a = @"// One; two.";') }
        @{ Name = 'a comment marker in a char literal'; Line = @('var a = ''/'';') }
        @{ Name = 'an entity'; Line = @('/// Writes a &lt;b&gt; and a &#59; and a &#x3B;.') }
        @{ Name = 'a code element'; Line = @('/// Writes <c>a; b</c>.') }
        @{ Name = 'a code element with a language'; Line = @('/// Writes <c language="csharp">a; b</c>.') }
        @{ Name = 'a code block over lines'; Line = @('/// <code>', '/// var a = 1;', '/// var b = 2;', '/// </code>') }
        @{ Name = 'a backtick span'; Line = @('// Writes `a; b`.') }
        @{ Name = 'the value of an example'; Line = @('/// <example>Mozilla/5.0 (Windows NT 10.0; Win64; x64)</example>') }
        @{ Name = 'a suppression without a semicolon in its reason'; Line = @('[SuppressMessage("Design", "CA1000", Justification = "One, two.")]') }
        @{ Name = 'a semicolon in a string that is no Justification'; Line = @('[SuppressMessage("Design", "CA1000;CA1001")]') }
        @{ Name = 'a Justification in a comment without a semicolon'; Line = @('// Justification = "One, two."') }
    ) {
        Get-Line 'src/Example.Library/A.cs' $Line | Should-BeCollection @()
    }

    It 'reads the Justification only in a C# file or a PowerShell script' {
        Get-Line 'src/a.mjs' @('const a = { Justification = "One; two." };') | Should-BeCollection @()
    }

    It 'reports the Justification of a suppression in <Path>' -ForEach @(
        @{
            Path = 'scripts/a.ps1'
            Line = @('[Diagnostics.CodeAnalysis.SuppressMessageAttribute(''R'', ''x'', Justification = ''One; two.'')]', 'param($x)')
            Expected = @(1)
        }
        @{
            Path = 'scripts/A.psm1'
            Line = @(
                '[System.Diagnostics.CodeAnalysis.SuppressMessage(''R'', '''',', '    Justification = "One; two.")]',
                'param()'
            )
            Expected = @(2)
        }
    ) {
        Get-Line $Path $Line | Should-BeCollection $Expected
    }

    It 'leaves a PowerShell <Name> alone' -ForEach @(
        @{
            Name = 'Justification without a semicolon'
            Line = @('[SuppressMessageAttribute(''R'', ''a;b'', Justification = ''One, two.'')]', 'param()')
        }
        @{ Name = 'hash table key Justification'; Line = @('$a = @{ Justification = ''One; two.'' } # SuppressMessage') }
    ) {
        Get-Line 'scripts/a.ps1' $Line | Should-BeCollection @()
    }
}

Describe 'comment-semicolon in the other code of the repository' {
    It 'reports <Name>' -ForEach @(
        @{ Name = 'a PowerShell comment'; Path = 'scripts/a.ps1'; Line = @('$a = 1', '# One; two.'); Expected = @(2) }
        @{ Name = 'a PowerShell module comment'; Path = 'scripts/A.psm1'; Line = @('$a = 1 # One; two.'); Expected = @(1) }
        @{
            Name = 'a PowerShell block comment'
            Path = 'scripts/a.ps1'
            Line = @('<#', '.SYNOPSIS', 'One; two.', '#>')
            Expected = @(3)
        }
        @{
            Name = 'a PowerShell data file comment'
            Path = 'PSScriptAnalyzerSettings.psd1'
            Line = @('@{', '    # One; two.', '}')
            Expected = @(2)
        }
        @{
            Name = 'a JavaScript line comment'
            Path = 'tools/a.mjs'
            Line = @('const a = 1; // One; two.')
            Expected = @(1)
        }
        @{
            Name = 'a JavaScript block comment'
            Path = 'tools/a.mjs'
            Line = @('/* One', 'two; three */')
            Expected = @(2)
        }
        @{
            Name = 'an MSBuild comment'
            Path = 'Directory.Build.props'
            Line = @('<Project>', '  <!-- One; two. -->', '</Project>')
            Expected = @(2)
        }
        @{ Name = 'a project comment'; Path = 'src/A/A.csproj'; Line = @('<!--', 'One; two.', '-->'); Expected = @(2) }
        @{ Name = 'a targets comment'; Path = 'Directory.Build.targets'; Line = @('<!-- One; two. -->'); Expected = @(1) }
        @{
            Name = 'a YAML comment'
            Path = '.github/workflows/a.yml'
            Line = @('on: push', '# One; two.')
            Expected = @(2)
        }
        @{
            Name = 'a YAML comment after a value'
            Path = '.github/dependabot.yml'
            Line = @('key: value # One; two.')
            Expected = @(1)
        }
        @{
            Name = 'an EditorConfig comment'
            Path = '.editorconfig'
            Line = @('# One; two.', 'root = true')
            Expected = @(1)
        }
        @{
            Name = 'an EditorConfig comment of a folder'
            Path = 'tests/A/.editorconfig'
            Line = @('## One; two.')
            Expected = @(1)
        }
        @{ Name = 'a shell comment'; Path = 'tests/githooks/test.sh'; Line = @('# One; two.'); Expected = @(1) }
        @{
            Name = 'a comment of a hook without an extension'
            Path = '.githooks/pre-commit'
            Line = @('# One; two.')
            Expected = @(1)
        }
        @{ Name = 'a TOML comment'; Path = '.gitleaks.toml'; Line = @('# One; two.'); Expected = @(1) }
        @{ Name = 'an ignore file comment'; Path = '.gitignore'; Line = @('# One; two.'); Expected = @(1) }
        @{ Name = 'a docker ignore file comment'; Path = '.dockerignore'; Line = @('# One; two.'); Expected = @(1) }
        @{ Name = 'an environment file comment'; Path = '.env'; Line = @('# One; two.'); Expected = @(1) }
        @{ Name = 'a C++ line comment'; Path = 'src/a.cpp'; Line = @('int a = 1; // One; two.'); Expected = @(1) }
        @{
            Name = 'a C++ documentation comment'
            Path = 'src/a.hpp'
            Line = @('/**', ' * One; two.', ' */')
            Expected = @(2)
        }
        @{ Name = 'a C comment'; Path = 'src/a.h'; Line = @('/* One; two. */'); Expected = @(1) }
        @{ Name = 'a TypeScript comment'; Path = 'src/a.ts'; Line = @('const a = 1; // One; two.'); Expected = @(1) }
        @{ Name = 'a TSX comment'; Path = 'src/a.tsx'; Line = @('<div>{/* One; two. */}</div>'); Expected = @(1) }
        @{ Name = 'a JSX comment'; Path = 'src/a.jsx'; Line = @('// One; two.'); Expected = @(1) }
        @{ Name = 'a CTS comment'; Path = 'src/a.cts'; Line = @('// One; two.'); Expected = @(1) }
        @{ Name = 'an MTS comment'; Path = 'src/a.mts'; Line = @('// One; two.'); Expected = @(1) }
        @{ Name = 'a CJS comment'; Path = 'src/a.cjs'; Line = @('// One; two.'); Expected = @(1) }
        @{
            Name = 'a Vue script comment'
            Path = 'src/A.vue'
            Line = @('<script>', 'const a = 1 // One; two.', '</script>')
            Expected = @(2)
        }
        @{
            Name = 'a Vue template comment'
            Path = 'src/A.vue'
            Line = @('<template><!-- One; two. --></template>')
            Expected = @(1)
        }
        @{ Name = 'a Vue style comment'; Path = 'src/A.vue'; Line = @('<style>/* One; two. */</style>'); Expected = @(1) }
        @{ Name = 'a CSS comment'; Path = 'src/a.css'; Line = @('a { color: red; }', '/* One; two. */'); Expected = @(2) }
        @{ Name = 'an SCSS block comment'; Path = 'src/a.scss'; Line = @('/* One', 'two; three */'); Expected = @(2) }
        @{ Name = 'an SCSS line comment'; Path = 'src/a.scss'; Line = @('$a: 1; // One; two.'); Expected = @(1) }
        @{ Name = 'a USS comment'; Path = 'Assets/a.uss'; Line = @('/* One; two. */'); Expected = @(1) }
        @{ Name = 'a UXML comment'; Path = 'Assets/a.uxml'; Line = @('<!-- One; two. -->'); Expected = @(1) }
        @{ Name = 'a XAML comment'; Path = 'src/a.xaml'; Line = @('<!-- One; two. -->'); Expected = @(1) }
        @{ Name = 'a Python comment'; Path = 'tools/a.py'; Line = @('x = 1# One; two.'); Expected = @(1) }
        @{ Name = 'a Python module docstring'; Path = 'tools/a.py'; Line = @('"""One; two."""'); Expected = @(1) }
        @{
            Name = 'a Python function docstring'
            Path = 'tools/a.py'
            Line = @('def f():', '    """', '    One; two.', '    """', '    return 1')
            Expected = @(3)
        }
        @{
            Name = 'a raw Python docstring with single quotes'
            Path = 'tools/a.py'
            Line = @('class A(B):', '    # fine', "    r'''One; two.'''")
            Expected = @(3)
        }
        @{ Name = 'an SQL line comment'; Path = 'db/a.sql'; Line = @('SELECT 1; -- One; two.'); Expected = @(1) }
        @{ Name = 'an SQL block comment'; Path = 'db/a.sql'; Line = @('/* One', 'two; three */'); Expected = @(2) }
        @{ Name = 'commented-out code'; Path = 'src/a.ts'; Line = @('// const a = 1;'); Expected = @(1) }
        @{
            Name = 'a YAML comment after a plain value with an apostrophe'
            Path = 'a.yml'
            Line = @('name: Check the author''s text # one; two')
            Expected = @(1)
        }
    ) {
        Get-Line $Path $Line | Should-BeCollection $Expected
    }

    It 'leaves <Name> alone' -ForEach @(
        @{ Name = 'a statement terminator in JavaScript'; Path = 'a.mjs'; Line = @('const a = 1;') }
        @{
            Name = 'the statements and strings of C++'
            Path = 'a.cpp'
            Line = @('auto a = "// One; two.";', 'auto b = R"(// One; two.)";', 'for (int i = 1''000; i > 0; i--) {}')
        }
        @{ Name = 'a semicolon in a PowerShell string'; Path = 'a.ps1'; Line = @('$a = ''One; two.''', '$b = "# One; two."') }
        @{
            Name = 'a line of a PowerShell here-string that starts with a hash'
            Path = 'a.ps1'
            Line = @('$a = @"', '# One; two.', '"@', '$b = @''', '<# One; two. #>', '''@')
        }
        @{ Name = 'a hash in a quoted YAML value'; Path = 'a.yml'; Line = @('- ''One # two; three''', 'key: ["a # b;", ''it''''s # c;'']') }
        @{ Name = 'a PowerShell requirement'; Path = 'a.ps1'; Line = @('#Requires -Modules @{ ModuleName = ''Pester''; ModuleVersion = ''6.2.0'' }') }
        @{ Name = 'a shebang'; Path = 'a.sh'; Line = @('#!/bin/sh -c a; b') }
        @{ Name = 'a code element in a PowerShell comment'; Path = 'a.ps1'; Line = @('# Writes `a; b`.') }
        @{ Name = 'an entity in an MSBuild comment'; Path = 'a.props'; Line = @('<!-- Writes &lt;a&gt; and &#59;. -->') }
        @{ Name = 'a list of properties'; Path = 'a.props'; Line = @('<NoWarn>CA1000;CA1001</NoWarn>') }
        @{ Name = 'an escaped semicolon of MSBuild'; Path = 'a.csproj'; Line = @('<Line Include="One%3B two." />') }
        @{ Name = 'a hash in a YAML value'; Path = 'a.yml'; Line = @('color: "#fff;"') }
        @{ Name = 'a hash that is no comment'; Path = 'a.yml'; Line = @('url: http://x/a#b;c') }
        @{ Name = 'a comment without a semicolon'; Path = 'a.yml'; Line = @('# One, two.') }
        @{ Name = 'a Markdown document'; Path = 'docs/a.md'; Line = @('<!-- One; two. -->', '# One; two.') }
        @{ Name = 'a file of a type it does not read'; Path = 'a.json'; Line = @('{ "a": "// One; two." }') }
        @{ Name = 'a list of banned symbols'; Path = 'BannedSymbols.txt'; Line = @('T:System.Linq.Enumerable;Use loops.') }
        @{ Name = 'an empty file'; Path = 'a.cs'; Line = @() }
        @{ Name = 'escaped slashes of a JavaScript regular expression'; Path = 'a.js'; Line = @('const a = /\/x\//; const b = /^\/\//; f();') }
        @{ Name = 'a CSS declaration'; Path = 'a.css'; Line = @('a { color: red; }') }
        @{ Name = 'two slashes in CSS'; Path = 'a.css'; Line = @('a { b: url(//x); } // c;') }
        @{ Name = 'the address of an unquoted url in SCSS'; Path = 'a.scss'; Line = @('a { b: url(http://x/a); c: url(//y); }') }
        @{ Name = 'a semicolon in a Python string'; Path = 'a.py'; Line = @('x = "# One; two."', "y = 'a\'# b;'") }
        @{ Name = 'a Python string that is no docstring'; Path = 'a.py'; Line = @('x = """', '# One; two.', '"""') }
        @{ Name = 'a Python string that starts a line of a call'; Path = 'a.py'; Line = @('f(', '    """SELECT 1;""",', ')') }
        @{ Name = 'two dashes in an SQL string over lines'; Path = 'a.sql'; Line = @("SELECT 'it''s", "-- one; two';") }
    ) {
        Get-Line $Path $Line | Should-BeCollection @()
    }
}

Describe 'the check over a repository' {
    BeforeAll {
        Import-ScriptModule 'ConventionFinding', 'ConventionRepository', 'CommentText', 'PlanRationaleRule',
        'UserTextSemicolonRule', 'CommentSemicolonRule', 'ConventionCheck'
    }

    It 'skips build output but not a committed generated file' {
        $text = '// One; two.'
        $repository = New-Repository 'comment-skips' @{
            'src/Example.Library/B.g.cs' = @($text)
            'src/Example.Library/C.cs' = @($text)
            'artifacts/obj/Example.Library/D.g.cs' = @($text)
            'docs/E.md' = @($text)
        }
        Get-Rule $repository | Should-BeCollection @('src/Example.Library/B.g.cs:1:comment-semicolon', 'src/Example.Library/C.cs:1:comment-semicolon')
    }

    It 'can be waived with a reason on the line above' {
        $allow = 'conventions-check:' + ' allow comment-semicolon - quoted text'
        $repository = New-Repository 'comment-waiver' @{ 'a.cs' = @("// $allow", '// One; two.', '// Three; four.') }
        Get-Rule $repository | Should-BeCollection @('a.cs:3:comment-semicolon')
    }
}
