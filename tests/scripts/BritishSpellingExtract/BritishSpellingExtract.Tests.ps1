#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'BritishSpellingExtract'
}

Describe 'Get-SpellingFileKind' {
    It 'reads <Path> as <Kind>' -ForEach @(
        @{ Path = 'a.md'; Kind = 'markdown' }
        @{ Path = 'a.txt'; Kind = 'text' }
        @{ Path = 'a.vue'; Kind = 'component' }
        @{ Path = 'a.cs'; Kind = 'csharp' }
        @{ Path = 'locales/en.json'; Kind = 'message' }
        @{ Path = 'i18n/locales/app/en_GB.json'; Kind = 'message' }
        @{ Path = 'Strings/en-gb/a.resw'; Kind = 'resource' }
        @{ Path = 'Resources.en-GB.resw'; Kind = 'resource' }
        @{ Path = 'a.ts'; Kind = 'code' }
        @{ Path = 'a.xaml'; Kind = 'code' }
        @{ Path = 'a.axaml'; Kind = 'code' }
        @{ Path = 'a.resx'; Kind = 'code' }
        @{ Path = '.githooks/pre-commit'; Kind = 'code' }
    ) {
        Get-SpellingFileKind -RelativePath $Path | Should-Be $Kind
    }

    It 'does not read <_>' -ForEach 'locales/en-us.json', 'locales/es-es.json', 'settings.json', 'en-gb.json',
    'Strings/en-us/a.resw', 'Strings/de-de/a.resw', 'a.png', 'LICENSE' {
        Get-SpellingFileKind -RelativePath $_ | Should-BeNull
    }
}

Describe 'Get-SpellingSpan' {
    It 'reads the comments and the text attributes of a view (<_>)' -ForEach 'a.xaml', 'a.axaml' {
        $span = @(Get-SpellingSpan -RelativePath $_ -Lines '<!-- one -->', '<TextBlock Text="two" />')

        $span.Kind | Should-BeCollection @('comment', 'attribute')
    }

    It 'reads the comments and the texts of <_>' -ForEach 'Texts.resx', 'Texts.App.resx', 'Texts.en.resx', 'Texts.en-GB.resx' {
        $span = @(Get-SpellingSpan -RelativePath $_ -Lines '<!-- one -->', '<data name="A"><value>two</value></data>')

        $span.Kind | Should-BeCollection @('comment', 'string')
    }

    It 'reads only the comments of <_>, which is no British English' -ForEach 'Texts.de.resx', 'Texts.en-US.resx',
    'Texts.zh-Hans.resx' {
        $span = @(Get-SpellingSpan -RelativePath $_ -Lines '<!-- one -->', '<data name="A"><value>two</value></data>')

        $span.Kind | Should-BeCollection @('comment')
    }

    It 'reads plain text as it is' {
        (Get-SpellingSpan -RelativePath 'a.txt' -Lines 'a `b` c').Text | Should-Be 'a `b` c'
    }
}
