#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'ConventionFinding', 'PathGlob', 'UserTextSemicolonRule'

    function script:Get-Line
    {
        [CmdletBinding()]
        [OutputType([int])]
        param([string]$Path, [string[]]$Line)

        $diagnostics = @(New-PathGlobMatcher -Globs 'src/Example.Library.Analyzers/**' -DotSegment)
        return Find-UserTextSemicolonFinding -Lines $Line -RelativePath $Path -Diagnostics $diagnostics |
            ForEach-Object { $_.Line }
    }
}

Describe 'user-text-semicolon in exception messages' {
    It 'reports <Name>' -ForEach @(
        @{ Name = 'a plain message'; Line = @('throw new InvalidOperationException("One; two.");'); Expected = @(1) }
        @{
            Name = 'a qualified exception'
            Line = @('throw new System.ArgumentException("One; two.", "name");')
            Expected = @(1)
        }
        @{ Name = 'a message on the next line'; Line = @('throw new Exception(', '    "One; two.");'); Expected = @(2) }
        @{ Name = 'an interpolated message'; Line = @('throw new Exception($"One {x}; two.");'); Expected = @(1) }
        @{ Name = 'a verbatim message'; Line = @('throw new Exception(@"One', 'two; three");'); Expected = @(2) }
        @{
            Name = 'a message after a comment'
            Line = @('/* new Exception("a; b") */ throw new Exception("One; two.");')
            Expected = @(1)
        }
        @{
            Name = 'a message after another argument'
            Line = @('throw new ArgumentOutOfRangeException(nameof(x), "Too small; use more.");')
            Expected = @(1)
        }
        @{
            Name = 'a message of a nested exception once'
            Line = @('throw new AggregateException(new Exception("One; two."));')
            Expected = @(1)
        }
        @{ Name = 'a variable of an exception type'; Line = @('JsonException cause = new("One; two.");'); Expected = @(1) }
        @{
            Name = 'a variable of a generic exception type'
            Line = @('FaultException<int> cause = new("One; two.");')
            Expected = @(1)
        }
        @{
            Name = 'a property of an exception type'
            Line = @('public JsonException Cause { get; } = new("One; two.");')
            Expected = @(1)
        }
        @{
            Name = 'a generic method that returns an exception'
            Line = @('static JsonException Fail<T>(T a) => new("One; two.");')
            Expected = @(1)
        }
        @{
            Name = 'a method that returns an exception'
            Line = @('static JsonException Fail(int a) => new("One; two.");')
            Expected = @(1)
        }
        @{ Name = 'a throw without a type'; Line = @('throw new("One; two.");'); Expected = @(1) }
        @{
            Name = 'the base call of an exception class'
            Line = @('class FooException : Exception', '{', '    public FooException() : base("Bad; value.") { }', '}')
            Expected = @(3)
        }
        @{
            Name = 'the this call of an exception class'
            Line = @('class FooException : Exception', '{', '    public FooException() : this("Bad; value.") { }', '}')
            Expected = @(3)
        }
        @{
            Name = 'the primary constructor of an exception class'
            Line = @('class FooException(string id) : InvalidOperationException($"Bad {id}; value.");')
            Expected = @(1)
        }
        @{
            Name = 'the base call of an exception class with a generic constraint'
            Line = @(
                'class FooException<T> : Exception where T : class', '{',
                '    public FooException() : base("Bad; value.") { }', '}'
            )
            Expected = @(3)
        }
    ) {
        Get-Line 'src/Example.Library/A.cs' $Line | Should-BeCollection $Expected
    }

    It 'leaves <Name> alone' -ForEach @(
        @{ Name = 'a message without one'; Line = @('throw new InvalidOperationException("One, two.");') }
        @{ Name = 'a semicolon after the call'; Line = @('throw new InvalidOperationException("One.");') }
        @{
            Name = 'the base call of a class that is no exception'
            Line = @('class Foo : Bar', '{', '    public Foo() : base("One; two.") { }', '}')
        }
        @{ Name = 'the primary constructor of a class that is no exception'; Line = @('class Foo(string id) : Bar("One; two.");') }
        @{ Name = 'a semicolon in a hole of an interpolation'; Line = @('throw new Exception($"One {Run(x; y)} two.");') }
        @{ Name = 'a variable of another type'; Line = @('Uri address = new("One; two.");') }
        @{ Name = 'a string that is no exception message'; Line = @('var text = "One; two.";') }
        @{ Name = 'an exception without a literal'; Line = @('throw new Exception(message);') }
        @{ Name = 'a constructor in a line comment'; Line = @('// throw new Exception("One; two.");') }
        @{ Name = 'a constructor in a block comment'; Line = @('/*', 'throw new Exception("One; two.");', '*/') }
        @{ Name = 'a constructor in a raw string'; Line = @('var source = """', '    throw new Exception("One; two.");', '    """;') }
        @{ Name = 'a constructor in a regular string'; Line = @('var source = "throw new Exception(\"One; two.\");";') }
        @{ Name = 'a quote in a char literal before a comment'; Line = @('var c = ''"''; // throw new Exception("One; two.");') }
    ) {
        Get-Line 'src/Example.Library/A.cs' $Line | Should-BeCollection @()
    }
}

Describe 'user-text-semicolon in log messages' {
    It 'reports a positional and a named message' {
        $line = @('[LoggerMessage(1, LogLevel.Error, "One; two.")]', '[LoggerMessage(', '    EventId = 2,', '    Message = "Three; four.")]')
        Get-Line 'src/App/Logging.cs' $line | Should-BeCollection @(1, 4)
    }

    It 'leaves a message without a semicolon alone' {
        Get-Line 'src/App/Logging.cs' @('[LoggerMessage(1, LogLevel.Error, "One, two.")]') | Should-BeCollection @()
    }

    It 'reads past a parenthesis in a comment' {
        Get-Line 'src/App/Logging.cs' @('[LoggerMessage(1, LogLevel.Error, // )', '    "One; two.")]') |
            Should-BeCollection @(2)
    }

    It 'leaves an attribute in a comment or a string alone' {
        Get-Line 'src/App/Logging.cs' @(
            '// [LoggerMessage(1, LogLevel.Error, "One; two.")]', 'var s = """',
            '[LoggerMessage(2, LogLevel.Error, "Three; four.")]', '""";'
        ) | Should-BeCollection @()
    }
}

Describe 'user-text-semicolon in the diagnostics of the analysers' {
    BeforeAll {
        $script:Path = 'src/Example.Library.Analyzers/A.cs'
    }

    It 'reports a title, a message format and a description' {
        $line = @(
            'private static readonly DiagnosticDescriptor Rule = new', '(', '    "EX1",', '    "Title; here",',
            '    "Message {0}; here",', '    "Cat",', '    DiagnosticSeverity.Warning,', '    true,',
            '    description: "Long; text."', ');'
        )
        Get-Line $script:Path $line | Should-BeCollection @(4, 5, 9)
    }

    It 'reports a constant that the descriptor uses' {
        $line = @('private const string Text = "One; two.";', 'private const string Other = "Three; four.";', 'private static readonly DiagnosticDescriptor Rule = new(Ids.A, "Title", Text, "Cat", DiagnosticSeverity.Warning, true);')
        Get-Line $script:Path $line | Should-BeCollection @(1)
    }

    It 'tells constants apart by their capital letters' {
        $line = @('private const string Text = "One; two.";', 'private const string text = "Three four.";', 'private static readonly DiagnosticDescriptor Rule = new(Ids.A, "Title", Text, "Cat", DiagnosticSeverity.Warning, true);')
        Get-Line $script:Path $line | Should-BeCollection @(1)
    }

    It 'reports the explicit constructor too' {
        Get-Line $script:Path @(
            'static readonly DiagnosticDescriptor Rule = new DiagnosticDescriptor("A", "T; t", "M", "C", s, true);'
        ) | Should-BeCollection @(1)
    }

    It 'leaves a descriptor in a raw string of a test alone' {
        Get-Line $script:Path @(
            'const string Source = """',
            '    static readonly DiagnosticDescriptor Rule = new("A", "T; t", "M", "C", s, true);', '    """;'
        ) | Should-BeCollection @()
    }

    It 'leaves a descriptor without a semicolon alone' {
        Get-Line $script:Path @(
            'static readonly DiagnosticDescriptor Rule = new("A", "Title", "Message", "C", s, true);'
        ) | Should-BeCollection @()
    }

    It 'does not read a string outside the analysers as a diagnostic text' {
        Get-Line 'src/Example.Library/A.cs' @(
            'static readonly DiagnosticDescriptor Rule = new("A", "T; t", "M", "C", s, true);'
        ) | Should-BeCollection @()
    }
}

Describe 'user-text-semicolon without analyser sources' {
    It 'reads no descriptor when no glob names it' {
        Find-UserTextSemicolonFinding -Lines @(
            'static readonly DiagnosticDescriptor Rule = new("A", "T; t", "M", "C", s, true);'
        ) -RelativePath 'src/Example.Library.Analyzers/A.cs' | Should-BeCollection @()
    }
}

Describe 'user-text-semicolon in the changelog' {
    It 'reports the unreleased section only' {
        $line = @(
            '# Changelog', '', '## [Unreleased]', '', '- Added a thing; and another.', '- Fine.', '', '## [1.0.0]',
            '', '- Old; entry.'
        )
        Get-Line 'CHANGELOG.md' $line | Should-BeCollection @(5)
    }

    It 'reads the section below <Heading> with its subheadings, up to the next version' -ForEach @(
        @{ Heading = '## [Unreleased]'; Sub = '### Fixes'; Next = '## [1.0.0]' }
        @{ Heading = '## Unreleased'; Sub = '### Fixes'; Next = '## 1.0.0' }
        @{ Heading = '# Unreleased'; Sub = '## Fixes'; Next = '# 1.0.0' }
        @{ Heading = '# 2.0.0-beta.8 (Unreleased)'; Sub = '## Fixes'; Next = '# 2.0.0-beta.7' }
        @{ Heading = '## [2.0.0] - unreleased'; Sub = '### Fixes'; Next = '## [1.0.0] - 2026-01-01' }
        @{ Heading = '## Unreleased'; Sub = '### Fixes'; Next = '# Older versions' }
    ) {
        $line = @('- Before; it.', $Heading, '- One; two.', $Sub, '- Three; four.', $Next, '- Old; entry.', $Sub, '- Old; too.')

        Get-Line 'CHANGELOG.md' $line | Should-BeCollection @(3, 5)
    }

    It 'reads a semicolon in a subheading of the section' {
        Get-Line 'CHANGELOG.md' @('# 2.0.0 (Unreleased)', '## Fixes; more') | Should-BeCollection @(2)
    }

    It 'reads nothing without an unreleased section' {
        Get-Line 'CHANGELOG.md' @('# Changelog', '', '## [1.0.0]', '- An unreleased thing; gone.') |
            Should-BeCollection @()
    }

    It 'leaves a semicolon in <Name> alone' -ForEach @(
        @{ Name = 'a code span'; Text = '- Reads `a; b` now.' }
        @{ Name = 'a code span of two backticks'; Text = '- Reads ``a`; b`` now.' }
        @{ Name = 'an entity'; Text = '- Writes &lt;x&gt; and &#59; now.' }
    ) {
        Get-Line 'CHANGELOG.md' @('## [Unreleased]', $Text) | Should-BeCollection @()
    }

    It 'leaves a semicolon in <Name> alone' -ForEach @(
        @{ Name = 'a fenced code block'; Text = '```csharp', 'var a = 1;', '```' }
        @{ Name = 'a fence in a list item'; Text = '- Now:', '', '  ~~~', '  a();', '  ~~~' }
        @{ Name = 'a fence that opens behind a list marker'; Text = '- ```', '  a();', '  ```' }
        @{ Name = 'indented code'; Text = 'Now:', '', '    a();' }
    ) {
        Get-Line 'CHANGELOG.md' (@('## [Unreleased]', '') + $Text) | Should-BeCollection @()
    }

    It 'reads no heading in a code block and reads on after it' {
        $line = @('## [Unreleased]', '', '```', '## [1.0.0]', '```', '- A; b.')
        Get-Line 'CHANGELOG.md' $line | Should-BeCollection @(6)
    }

    It 'reads an empty changelog' {
        Get-Line 'CHANGELOG.md' @() | Should-BeCollection @()
    }

    It 'does not read another Markdown file' {
        Get-Line 'docs/a.md' @('## [Unreleased]', 'One; two.') | Should-BeCollection @()
    }
}
