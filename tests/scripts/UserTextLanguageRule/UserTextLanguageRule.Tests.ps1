#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionCheck', 'UserTextLanguageRule'
}

Describe 'user-text-semicolon in language files' {
    It 'reports a semicolon in <Path>' -ForEach @(
        @{
            Path = 'Strings/en-gb/A.resw'
            Line = '<data name="A.Text">', '  <value>One; two</value>', '</data>'
            Expected = 2
        }
        @{ Path = 'Texts.resx'; Line = '<data name="A">', '  <value>One', 'two; three; four</value>', '</data>'; Expected = 3 }
        @{ Path = 'locales/en-gb.json'; Line = '{', '  "a": "One; two"', '}'; Expected = 2 }
    ) {
        $repository = New-Repository 'language' @{ $Path = $Line }
        Get-Rule $repository | Should-BeCollection @("${Path}:${Expected}:user-text-semicolon")
    }

    It 'reports each line of a text, so a change of a later line is found' {
        $lines = '<data name="A">', '  <value>One; two', 'three', 'four; five</value>', '</data>'
        $found = Find-LanguageUserTextFinding -Lines $lines -Extension '.resx'
        $found.Line | Should-BeCollection @(2, 4)
    }

    It 'leaves <Name> over several lines alone and reports the line after it' -ForEach @(
        @{ Name = 'code'; Start = '&lt;code&gt;'; End = '&lt;/code&gt;' }
        @{ Name = 'a tag'; Start = '&lt;b style="'; End = '"&gt;' }
    ) {
        $lines = '<data name="A">', "  <value>One $Start", 'a: b;', "$End two", 'three; four</value>', '</data>'
        $found = Find-LanguageUserTextFinding -Lines $lines -Extension '.resx'
        $found.Line | Should-BeCollection @(5)
    }

    It 'reads a line break inside a JSON text' {
        $found = Find-LanguageUserTextFinding -Lines '{', ' "a": "One\ntwo; three"', '}' -Extension '.json'
        $found.Line | Should-BeCollection @(2)
    }

    It 'reads past an entry without a value' {
        $lines = '<data name="A">', '</data>', '<data name="B"><value>One; two</value></data>'
        $found = Find-LanguageUserTextFinding -Lines $lines -Extension '.resx'
        $found.Line | Should-BeCollection @(3)
    }

    It 'names the text' {
        $found = Find-LanguageUserTextFinding -Lines '{ "title": "One; two" }' -Extension '.json'
        $found.Message | Should-BeString 'A semicolon in the text title: write two sentences, or use a comma or a colon.'
    }

    It 'leaves <Name> alone' -ForEach @(
        @{ Name = 'an entity'; Text = 'One&nbsp;two' }
        @{ Name = 'code between backticks'; Text = 'Write `a; b` there' }
        @{ Name = 'code between tags'; Text = 'Write <code>a; b</code> there' }
        @{ Name = 'the style of a tag'; Text = "<b style='color: red; margin: 0'>One</b>" }
    ) {
        Find-LanguageUserTextFinding -Lines "{ ""a"": ""$Text"" }" -Extension '.json' | Should-BeNull
    }

    It 'leaves the file of another language alone' {
        $repository = New-Repository 'other' @{ 'locales/de-de.json' = '{ "a": "Eins; zwei" }' }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'leaves a text alone that no-translate keeps, also in the copy of its source' {
        $entry = '<data name="A.Text">', '  <value>One; two</value>'
        $repository = New-Repository 'verbatim' @{
            'Strings/en-gb/A.resw' = @($entry; '  <comment>no-translate</comment>'; '</data>')
            'Strings/en-us/A.resw' = @($entry; '</data>')
        }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'takes a waiver above the entry' {
        $repository = New-Repository 'waived' @{ 'Texts.resx' = @(
                "<!-- $script:Allow user-text-semicolon - The text quotes a command -->"
                '<data name="A" xml:space="preserve">', '  <value>One; two</value>', '</data>'
            )
        }
        Get-Rule $repository | Should-BeCollection @()
    }
}
