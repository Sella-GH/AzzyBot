#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'BritishSpellingCode'

    # The lines and kinds of the spans that still hold the word after the extraction
    function script:Select-Word
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([object[]]$Span, [string]$Word)

        return $Span | Where-Object { $_.Text -match "\b$Word\b" } | ForEach-Object { "$($_.Line):$($_.Kind)" }
    }

    function script:Get-CSharp
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$Line, [string]$Word = 'color')

        return Select-Word @(Get-CSharpSpellingSpan -Lines $Line) $Word
    }

    function script:Get-Code
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Path, [string[]]$Line, [string]$Word = 'color')

        $extension = [System.IO.Path]::GetExtension($Path)
        return Select-Word @(Get-CodeSpellingSpan -RelativePath $Path -Lines $Line -Extension $extension) $Word
    }
}

Describe 'Get-CSharpSpellingSpan' {
    It 'reads comments and strings' {
        Get-CSharp @(
            '// a color', '/* one', '   color */', 'var a = "the color";', 'var b = @"one', 'color";', 'var c = """',
            'color', '""";'
        ) |
            Should-BeCollection @('1:comment', '3:comment', '4:string', '6:string', '8:string')
    }

    It 'leaves out the holes of an interpolated string: <Code>' -ForEach @(
        @{ Code = '$"{value.Color.R},{value.Color.G}"' }
        @{ Code = '$@"{color} of {items.Select(x => new { color = x })}"' }
        @{ Code = '$$"""{ "a": {{color}} }"""' }
    ) {
        Get-CSharp @("var a = $Code;") | Should-BeCollection @()
    }

    It 'keeps the text around the holes and in doubled braces' {
        Get-CSharp @('var a = $"{{color}} is a {value} color";') | Should-BeCollection @('1:string')
    }

    It 'leaves out a key of a contract attribute: <Code>' -ForEach @(
        @{ Code = '[System.Text.Json.Serialization.JsonPropertyName("color")]' }
        @{ Code = '[Column( "color")]' }
        @{ Code = '[Route("color")]' }
        @{ Code = '[SuppressMessage("color", "CA1308:x")]' }
    ) {
        Get-CSharp @($Code) | Should-BeCollection @()
    }

    It 'leaves out the code of a comment: <Code>' -ForEach @(
        @{ Code = '/// Uses <c>color</c>.' }
        @{ Code = '/// <see cref="Theme.color"/>' }
        @{ Code = '/// <param name="color">The shade.</param>' }
        @{ Code = '// Uses `color`.' }
    ) {
        Get-CSharp @($Code) | Should-BeCollection @()
    }

    It 'finds a word behind an escape' {
        Get-CSharp @('var a = "one\ncolor two";') | Should-BeCollection @('1:string')
    }

    It 'takes a literal without white space for a text of names' {
        @(Get-CSharpSpellingSpan -Lines 'var a = "x-color"; var b = "a color";').Hyphenated |
            Should-BeCollection @($true, $false)
    }
}

Describe 'Get-CodeSpellingSpan' {
    It 'reads the comments of <Path>' -ForEach @(
        @{ Path = 'a.ps1'; Line = '# the color' }
        @{ Path = 'a.psm1'; Line = '<# the color #>' }
        @{ Path = 'a.py'; Line = '# the color' }
        @{ Path = 'a.sh'; Line = '# the color' }
        @{ Path = 'a.yml'; Line = 'a: 1 # the color' }
        @{ Path = 'a.ts'; Line = 'const a = "https://example.test/"; // the color' }
        @{ Path = 'a.css'; Line = '.a { color: red; /* the color */ }' }
        @{ Path = 'a.csproj'; Line = '<!-- the color -->' }
    ) {
        Get-Code $Path @($Line) | Should-BeCollection @('1:comment')
    }

    It 'reads no string of <Path>' -ForEach @(
        @{ Path = 'a.ts'; Line = 'const a = "the color of it";' }
        @{ Path = 'a.js'; Line = 'const a = "//color";' }
        @{ Path = 'a.py'; Line = 'a = "the color"' }
        @{ Path = 'a.css'; Line = '.a::after { content: "color"; }' }
    ) {
        Get-Code $Path @($Line) | Should-BeCollection @()
    }

    It 'reads the messages of a script and leaves out its other strings' {
        Get-Code 'a.ps1' @(
            '$a = ''color''', 'Write-Host "The `ncolor of $($color.Name)"', 'throw ''The `color` of it'''
        ) | Should-BeCollection @('2:message')
    }

    It 'reads the echo of a hook' {
        @(
            Get-CodeSpellingSpan -RelativePath '.githooks/pre-commit' -Lines 'echo "no color"' -Extension '.sh' |
                ForEach-Object Kind
            ) | Should-BeCollection @('message')
        }

        It 'leaves out the name after .PARAMETER' {
            Get-Code 'a.ps1' @('<#', '.PARAMETER Color', '    The shade.', '#>') 'Color' | Should-BeCollection @()
        }

        It 'leaves out the title of a rule in .editorconfig, but not the reason below it' {
            Get-Code '.editorconfig' @('## Normalize the color', '## Off: the color stays.', 'a = none') |
                Should-BeCollection @('2:comment')
    }

    It 'leaves out the comment that the designer writes into a resource file' {
        Get-Code 'a.resx' @('<!--', '  Microsoft ResX Schema', '  color', '-->', '<!-- color -->') |
            Should-BeCollection @('5:comment')
    }
}
