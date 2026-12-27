#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'BritishSpellingMarkup'
}

Describe 'Get-ViewSpellingSpan' {
    It 'reads the text attributes without the markup extensions and the other attributes' {
        $span = @(Get-ViewSpellingSpan -Lines @(
                '<Button Content="The color"'
                '        ToolTipService.ToolTip="A color"'
                '        Text="{x:Bind Color}"'
                '        Tag="color"'
                '        AutomationProperties.Name="Color" />'
                '<!-- Text="color" -->'
            ))

        $span.Line | Should-BeCollection @(1, 2, 5)
        $span.Kind | Should-BeCollection @('attribute', 'attribute', 'attribute')
    }

    It 'reads <_>' -ForEach 'ToolTip.Tip', 'PlaceholderText', 'OnContent', 'OffContent', 'AutomationProperties.HelpText' {
        (Get-ViewSpellingSpan -Lines "<A $_=`"two`" />").Text | Should-Be 'two'
    }
}

Describe 'Get-ResourceSpellingSpan' {
    It 'reads the values and the comments of the text entries only' {
        $span = @(Get-ResourceSpellingSpan -Lines @(
                '<root>'
                '  <!-- <data name="Example"><value>color</value></data> -->'
                '  <resheader name="a"><value>color</value></resheader>'
                '  <data name="Color" xml:space="preserve">'
                '    <value>The mode</value>'
                '    <comment>The note</comment>'
                '  </data>'
                '  <data name="Logo" type="System.Byte[]"><value>logo</value></data>'
                '</root>'
            ))

        $span.Text | Should-BeCollection @('The mode', 'The note')
        $span.Line | Should-BeCollection @(5, 6)
        $span.Kind | Should-BeCollection @('string', 'comment')
    }
}

Describe 'Get-MessageFileSpellingSpan' {
    It 'reads the values and never the keys' {
        $span = @(Get-MessageFileSpellingSpan -Lines '{', '  "colorMode" : "one\ncolor",', '  "list": ["two", "`code`"]', '}')

        $span.Line | Should-BeCollection @(2, 3, 3)
        $span[0].Text | Should-Be '"one  color"'
        $span[1].Text | Should-Be '"two"'
    }
}
