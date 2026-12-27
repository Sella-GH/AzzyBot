#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LanguageFile'
}

Describe 'Test-LanguageFile' {
    It 'gives <Expected> for <Path>' -ForEach @(
        @{ Path = 'Strings/en-gb/Controls.resw'; Expected = $true }
        @{ Path = 'Strings/en-US/Controls.resw'; Expected = $true }
        @{ Path = 'Strings/Controls.en-gb.resw'; Expected = $true }
        @{ Path = 'Strings/Controls.resw'; Expected = $false }
        @{ Path = 'Strings/de-de/Controls.resw'; Expected = $false }
        @{ Path = 'Texts.resx'; Expected = $true }
        @{ Path = 'Texts.en.resx'; Expected = $true }
        @{ Path = 'Texts.de.resx'; Expected = $false }
        @{ Path = 'locales/en-gb.json'; Expected = $true }
        @{ Path = 'locales/en/pages.json'; Expected = $true }
        @{ Path = 'locales/de.json'; Expected = $false }
        @{ Path = 'package.json'; Expected = $false }
        @{ Path = 'Page.xaml'; Expected = $false }
    ) {
        Test-LanguageFile -RelativePath $Path | Should-Be $Expected
    }
}

Describe 'Get-LanguageText' {
    It 'reads the entries of a resource file with their lines' {
        $lines = @(
            '<!--', '  <data name="Example"><value>an example</value></data>', '-->'
            '<data name="One.Text" xml:space="preserve">', '  <value>First &amp; second</value>', '</data>'
            '<data name="Two.Text"><value>On one line</value></data>'
        )
        $found = @(Get-LanguageText -Lines $lines -Extension '.resw')
        @($found.Name) | Should-BeCollection @('One.Text', 'Two.Text')
        @($found.Part.Text) | Should-BeCollection @('First & second', 'On one line')
        @($found.Part.Line) | Should-BeCollection @(5, 7)
        @($found.AlsoLine) | Should-BeCollection @(4, 7)
    }

    It 'gives a text over several lines a part for each line' {
        $lines = '<data name="A">', '  <value>One', '<!-- two -->', 'three</value>', '</data>'
        $found = @(Get-LanguageText -Lines $lines -Extension '.resx')
        $found.Count | Should-Be 1
        @($found[0].Part.Text) | Should-BeCollection @('One', '<!-- two -->', 'three')
        @($found[0].Part.Line) | Should-BeCollection @(2, 3, 4)
    }

    It 'marks the text that a no-translate comment keeps' {
        $lines = @(
            '<data name="A">', '  <value>ms</value>', '  <comment>no-translate</comment>', '</data>'
            '<data name="B">', '  <value>s</value>', '  <comment>a note</comment>', '</data>'
        )
        @((Get-LanguageText -Lines $lines -Extension '.resw').KeepsForm) | Should-BeCollection @($true, $false)
    }

    It 'leaves out an entry with a type, which holds a file' {
        $lines = '<data name="Icon" type="System.Resources.ResXFileRef">', '  <value>a.png;b</value>', '</data>'
        Get-LanguageText -Lines $lines -Extension '.resx' | Should-BeNull
    }

    It 'reads each text of a JSON file and no key' {
        $lines = '{', '  "$schema": "https://example.org",', '  "a": { "b": "One", "c": "Say \"hi\"" },', '  "d": ["Two"]', '}'
        $found = @(Get-LanguageText -Lines $lines -Extension '.json')
        @($found.Name) | Should-BeCollection @('b', 'c', 'd')
        @($found.Part.Text) | Should-BeCollection @('One', 'Say "hi"', 'Two')
        @($found.Part.Line) | Should-BeCollection @(3, 3, 4)
    }

    It 'keeps a text with a wrong escape as it is written' {
        (Get-LanguageText -Lines '{ "a": "C:\path" }' -Extension '.json').Part.Text | Should-BeString 'C:\path'
    }

    It 'gives nothing for an empty file' -ForEach '.json', '.resw' {
        Get-LanguageText -Lines @() -Extension $_ | Should-BeNull
        Get-LanguageText -Lines '' -Extension $_ | Should-BeNull
    }
}

Describe 'Get-SourceVerbatimName' {
    It 'gives <Count> names of a source that marks as many' -ForEach @(
        @{ Count = 0 }
        @{ Count = 1 }
        @{ Count = 2 }
    ) {
        $source = foreach ($n in 1..2)
        {
            "<data name=""Unit$n.Header"">"
            if ($n -le $Count)
            {
                '  <comment>no-translate</comment>'
            }
            '</data>'
        }
        $repository = New-Repository "verbatim-$Count" @{ 'Strings/en-gb/A.resw' = $source }

        @(Get-SourceVerbatimName -Root $repository -RelativePath 'Strings/en-us/A.resw').Count | Should-Be $Count
    }
}
