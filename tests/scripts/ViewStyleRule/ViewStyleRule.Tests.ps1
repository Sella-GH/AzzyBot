#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'ViewStyleRule'
}

Describe 'Find-ViewStyleFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a Binding'; Line = '<TextBlock Text="{Binding Title}" />'; Text = 'A Binding finds *' }
        @{ Case = 'an italic element'; Line = '<Italic>a</Italic>'; Text = 'Bold and italic text *' }
        @{ Case = 'a bold weight'; Line = '<Run FontWeight="Bold" />'; Text = 'Bold and italic text *' }
        @{ Case = 'an italic style'; Line = '<Run FontStyle="Italic" />'; Text = 'Bold and italic text *' }
        @{ Case = 'a radius as a number'; Line = '<Border CornerRadius="4" />'; Text = 'A corner takes *' }
        @{ Case = 'a radius as four numbers'; Line = '<Border CornerRadius="0,0,4,4" />'; Text = 'A corner takes *' }
        @{ Case = 'a small text'; Line = '<TextBlock FontSize="11.5" />'; Text = '*this one has 11.5.' }
        @{ Case = 'a small text in semibold'; Line = '<TextBlock FontSize="12" FontWeight="SemiBold" />'; Text = '*this one has 12.' }
        @{ Case = 'a small text in a setter'; Line = '<Setter Property="FontSize" Value="11" />'; Text = '*this one has 11.' }
        @{ Case = 'a bold weight in a setter'; Line = '<Setter Property="FontWeight" Value="Bold" />'; Text = 'Bold and italic text *' }
        @{ Case = 'a radius in a setter'; Line = '<Setter Property="CornerRadius" Value="4" />'; Text = 'A corner takes *' }
        @{ Case = 'a style without BasedOn'; Line = '<Style TargetType="Button">'; Text = 'The style of Button *' }
        @{
            Case = 'theme dictionaries without HighContrast'
            Line = '<ResourceDictionary.ThemeDictionaries><ResourceDictionary x:Key="Light" /></ResourceDictionary.ThemeDictionaries>'
            Text = 'The theme dictionaries *'
        }
    ) {
        $found = @(Find-ViewStyleFinding -Lines '<Page>', $Line -Extension '.xaml')

        $found.Count | Should-Be 1
        $found[0].Line | Should-Be 2
        $found[0].Rule | Should-BeString 'view-style'
        $found[0].Message | Should-BeLikeString $Text -CaseSensitive
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'an x:Bind'; Line = , '<TextBlock Text="{x:Bind Title, Mode=OneWay}" />' }
        @{ Case = 'a semibold text of 14 pixels'; Line = , '<TextBlock FontSize="14" FontWeight="SemiBold" />' }
        @{ Case = 'a text of 12 pixels'; Line = , '<TextBlock FontSize="12" />' }
        @{ Case = 'a small icon'; Line = , '<FontIcon FontSize="10" Glyph="a" />' }
        @{ Case = 'a small source of an icon'; Line = , '<FontIconSource FontSize="10" Glyph="a" />' }
        @{ Case = 'a small icon of a library'; Line = , '<controls:SymbolIcon FontSize="10" />' }
        @{ Case = 'a small icon in a style'; Line = '<Style TargetType="FontIcon">', '<Setter Property="FontSize" Value="10" />', '</Style>' }
        @{ Case = 'a radius from a resource'; Line = , '<Border CornerRadius="{ThemeResource ControlCornerRadius}" />' }
        @{ Case = 'a corner without a radius'; Line = , '<Border CornerRadius="0" />' }
        @{ Case = 'a style with BasedOn'; Line = '<Style TargetType="Button"', '    BasedOn="{StaticResource DefaultButtonStyle}">' }
        @{ Case = 'a style of WPF, which keeps the default look'; Line = , '<Style TargetType="{x:Type Button}">' }
        @{ Case = 'a style of an element without a default'; Line = , '<Style TargetType="StackPanel">' }
        @{ Case = 'a style of a control of our own'; Line = , '<Style TargetType="local:Card">' }
        @{
            Case = 'theme dictionaries with HighContrast'
            Line = '<ResourceDictionary.ThemeDictionaries>', '<ResourceDictionary x:Key="HighContrast" />', '</ResourceDictionary.ThemeDictionaries>'
        }
        @{ Case = 'a comment'; Line = , '<!-- <Italic>a</Italic> -->' }
        @{ Case = 'an empty file'; Line = @() }
    ) {
        Find-ViewStyleFinding -Lines $Line -Extension '.xaml' | Should-BeCollection @()
    }

    It 'reports <Case> in a view of Avalonia' -ForEach @(
        @{ Case = 'a ReflectionBinding'; Line = '<TextBlock Text="{ReflectionBinding Title}" />'; Text = 'A ReflectionBinding finds *' }
        @{ Case = 'a ReflectionBinding as an element'; Line = '<ReflectionBinding Path="Title" />'; Text = 'A ReflectionBinding finds *' }
        @{ Case = 'compiled bindings that are off'; Line = '<UserControl x:CompileBindings="False">'; Text = 'Without compiled bindings *' }
        @{ Case = 'a bold element'; Line = '<Bold>a</Bold>'; Text = 'Bold and italic text *' }
        @{ Case = 'a heavy weight'; Line = '<TextBlock FontWeight="Heavy" />'; Text = 'Bold and italic text *' }
        @{ Case = 'an italic style of an attached property'; Line = '<Border TextElement.FontStyle="Italic" />'; Text = 'Bold and italic text *' }
        @{ Case = 'a small text'; Line = '<TextBlock FontSize="11" />'; Text = '*this one has 11.' }
        @{ Case = 'a small text in a setter'; Line = '<Setter Property="TextElement.FontSize" Value="11" />'; Text = '*this one has 11.' }
        @{
            Case = 'a small text in semibold in two setters'
            Line = '<Setter Property="FontSize" Value="13" /><Setter Property="FontWeight" Value="DemiBold" />'
            Text = '*this one has 13.'
        }
        @{ Case = 'a radius as a number'; Line = '<Border CornerRadius="4 4 0 0" />'; Text = 'A corner takes *' }
        @{ Case = 'a theme of a control without BasedOn'; Line = '<ControlTheme TargetType="Button">'; Text = 'The ControlTheme of Button *' }
        @{ Case = 'a theme of a type without BasedOn'; Line = '<ControlTheme TargetType="{x:Type Button}">'; Text = 'The ControlTheme of Button *' }
    ) {
        $found = @(Find-ViewStyleFinding -Lines '<UserControl>', $Line -Extension '.axaml')

        $found.Count | Should-Be 1
        $found[0].Line | Should-Be 2
        $found[0].Message | Should-BeLikeString $Text -CaseSensitive
    }

    It 'allows <Case> in a view of Avalonia' -ForEach @(
        @{ Case = 'a Binding, which is compiled'; Line = , '<TextBlock Text="{Binding Title}" />' }
        @{ Case = 'compiled bindings that are on'; Line = , '<UserControl x:CompileBindings="True">' }
        @{ Case = 'a style, which only adds to the look'; Line = , '<Style Selector="Button.accent">' }
        @{ Case = 'a semibold title'; Line = '<Setter Property="FontSize" Value="20" />', '<Setter Property="FontWeight" Value="SemiBold" />' }
        @{ Case = 'a small icon in a style'; Line = '<Style Selector="local|FontIcon.small">', '<Setter Property="FontSize" Value="10" />', '</Style>' }
        @{ Case = 'a radius from a resource'; Line = , '<Border CornerRadius="{DynamicResource ControlCornerRadius}" />' }
        @{ Case = 'a theme with BasedOn'; Line = , '<ControlTheme TargetType="Button" BasedOn="{StaticResource {x:Type Button}}">' }
        @{ Case = 'a theme of a control of our own'; Line = , '<ControlTheme TargetType="local:Card">' }
        @{
            Case = 'theme dictionaries with Light and Dark'
            Line = , '<ResourceDictionary.ThemeDictionaries><ResourceDictionary x:Key="Light" /><ResourceDictionary x:Key="Dark" /></ResourceDictionary.ThemeDictionaries>'
        }
    ) {
        Find-ViewStyleFinding -Lines $Line -Extension '.axaml' | Should-BeCollection @()
    }
}
