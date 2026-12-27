#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'BritishSpellingName'

    function script:Test-Word
    {
        [CmdletBinding()]
        [OutputType([bool])]
        param([string]$Text, [string]$Word)

        $index = $Text.IndexOf($Word, [System.StringComparison]::OrdinalIgnoreCase)

        return Test-SpellingName -Text $Text -Index $index -Length $Word.Length
    }
}

Describe 'Test-SpellingName' {
    It 'takes <Text> for a name' -ForEach @(
        @{ Text = 'see https://example.test/color for it' }
        @{ Text = 'see www.example.test/color' }
        @{ Text = 'mail color@example.test' }
        @{ Text = 'in src/color/Theme.cs' }
        @{ Text = 'in ./color' }
        @{ Text = 'in docs\color\notes' }
        @{ Text = 'the file color.css' }
        @{ Text = 'read value.color here' }
        @{ Text = 'call Color() first' }
        @{ Text = 'set color="primary"' }
        @{ Text = 'theme=color' }
        @{ Text = 'the style color:red' }
        @{ Text = 'a {color} placeholder' }
        @{ Text = 'the <color> tag' }
        @{ Text = 'the $color variable' }
        @{ Text = 'the @color rule' }
        @{ Text = 'the #color anchor' }
        @{ Text = 'on %color%' }
        @{ Text = 'run it with --color' }
        @{ Text = 'run it with -Color' }
        @{ Text = 'call Color-Theme first' }
        @{ Text = 'call Get-Color first' }
        @{ Text = 'the Color::Red value' }
    ) {
        Test-Word $Text 'color' | Should-BeTrue
    }

    It 'takes <Text> for prose' -ForEach @(
        @{ Text = 'the color of it' }
        @{ Text = 'pick a color.' }
        @{ Text = 'pick a color: red or blue' }
        @{ Text = 'color(s) of it' }
        @{ Text = 'and/or color' }
        @{ Text = 'color/shade' }
        @{ Text = 'a color - and more' }
        @{ Text = 'wait...color' }
        @{ Text = '"color"' }
        @{ Text = 'a multi-color design' }
    ) {
        Test-Word $Text 'color' | Should-BeFalse
    }
}
