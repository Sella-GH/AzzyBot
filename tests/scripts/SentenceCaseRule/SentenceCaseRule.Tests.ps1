#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionCheck', 'SentenceCaseRule'
}

Describe 'sentence-case' {
    It 'gives <Expected> for <Value>' -ForEach @(
        @{ Value = 'Check for updates'; Expected = $null }
        @{ Value = 'Check for Updates'; Expected = 'Check for updates' }
        @{ Value = 'check for updates'; Expected = 'Check for updates' }
        @{ Value = 'Every 2 Days'; Expected = 'Every 2 days' }
        @{ Value = 'Are You Sure You Want to Uninstall {0}?'; Expected = 'Are you sure you want to uninstall {0}?' }
        @{ Value = '{0} Download'; Expected = '{0} download' }
        @{ Value = 'Enable FPS Counter'; Expected = 'Enable FPS counter' }
        @{ Value = 'Auto-Update'; Expected = 'Auto-update' }
        @{ Value = 'Auto-update'; Expected = $null }
        @{ Value = 'What I changed'; Expected = $null }
        @{ Value = "What I'll change"; Expected = $null }
        @{ Value = 'Nothing was found. Try again?'; Expected = $null }
        @{ Value = 'Nothing was found. try again?'; Expected = 'Nothing was found. Try again?' }
        @{ Value = 'Warning: File missing'; Expected = $null }
        @{ Value = 'Warning: file missing'; Expected = $null }
        @{ Value = 'Click "Check for updates"'; Expected = $null }
        @{ Value = 'Enable radio (Disabling saves bandwidth)'; Expected = $null }
        @{ Value = 'Export | Import'; Expected = $null }
        @{ Value = 'iOS support'; Expected = $null }
        @{ Value = 'Open appsettings.json'; Expected = $null }
        @{ Value = '3D viewer'; Expected = $null }
        @{ Value = ''; Expected = $null }
    ) {
        Get-SentenceCaseForm -Text $Value | Should-Be $Expected
    }

    It 'keeps a name of the list: <Value> gives <Expected>' -ForEach @(
        @{ Value = 'Open Visual Studio'; Expected = $null }
        @{ Value = 'Open Visual Studio Settings'; Expected = 'Open Visual Studio settings' }
        @{ Value = 'Open the Visual Studios'; Expected = 'Open the visual studios' }
        @{ Value = 'Open the Studio'; Expected = 'Open the studio' }
        @{ Value = 'npm Packages'; Expected = 'npm packages' }
    ) {
        Get-SentenceCaseForm -Text $Value -KeptName 'Visual Studio', 'npm' | Should-Be $Expected
    }

    It 'reports a label of an English resw file and names the expected form' {
        $repository = New-RuleRepository 'sentence-case' 'resw' @{ 'src/Strings/en-gb/Controls.resw' = @(
                '<data name="Check.Content" xml:space="preserve">'
                '  <value>Check for Updates</value>'
                '</data>'
                '<data name="Note.Text" xml:space="preserve">'
                '  <value>check for updates</value>'
                '</data>'
                '<data name="Hint.Header" xml:space="preserve">'
                '  <value>This is a sentence.</value>'
                '</data>'
                '<data name="Fine.Title" xml:space="preserve">'
                '  <value>Check for updates</value>'
                '</data>'
            )
        }
        $found = @(Get-Finding $repository)
        $found.Count | Should-Be 1
        $found[0].Line | Should-Be 2
        $found[0].Rule | Should-BeString 'sentence-case'
        $found[0].Message | Should-BeLikeString '*Check.Content*"Check for updates"*' -CaseSensitive
    }

    It 'leaves a value alone that a no-translate comment keeps verbatim' {
        $repository = New-RuleRepository 'sentence-case' 'resw-verbatim' @{
            'Strings/en/A.resw' = @(
                '<data name="Unit.Header" xml:space="preserve">'
                '  <value>ms</value>'
                '  <comment>no-translate</comment>'
                '</data>'
                '<data name="Other.Header" xml:space="preserve">'
                '  <value>no limit</value>'
                '  <comment>a note for translators</comment>'
                '</data>'
            )
        }
        Get-Rule $repository | Should-BeCollection @('Strings/en/A.resw:6:sentence-case')
    }

    It 'leaves a value of another English file alone that its en-gb source marks no-translate' -ForEach @(
        @{ Source = 'Strings/en-gb/A.resw'; Copy = 'Strings/en-us/A.resw' }
        @{ Source = 'Strings/A.en-gb.resw'; Copy = 'Strings/A.en-us.resw' }
    ) {
        $repository = New-RuleRepository 'sentence-case' "resw-source-$($Copy.Length)" @{
            $Source = @(
                '<data name="Unit.Header" xml:space="preserve">', '  <value>ms</value>',
                '  <comment>no-translate</comment>', '</data>'
            )
            $Copy = @(
                '<data name="Unit.Header" xml:space="preserve">', '  <value>ms</value>', '</data>',
                '<data name="Other.Header" xml:space="preserve">', '  <value>no limit</value>', '</data>'
            )
        }
        Get-Rule $repository | Should-BeCollection @("${Copy}:5:sentence-case")
    }

    It 'reads the en-gb source of -Staged from the index, not from the working tree' {
        $repository = New-RuleRepository 'sentence-case' 'resw-source-staged'
        Set-RepositoryFile $repository 'Strings/en-gb/A.resw' @(
            '<data name="Unit.Header" xml:space="preserve">', '  <value>ms</value>', '</data>'
        )
        Set-RepositoryFile $repository 'Strings/en-us/A.resw' @(
            '<data name="Unit.Header" xml:space="preserve">', '  <value>ms</value>', '</data>'
        )
        git -C $repository add Strings
        Set-RepositoryFile $repository 'Strings/en-gb/A.resw' @(
            '<data name="Unit.Header" xml:space="preserve">', '  <value>ms</value>',
            '  <comment>no-translate</comment>', '</data>'
        )
        Get-Rule $repository @{ Staged = $true } | Should-BeCollection @('Strings/en-gb/A.resw:2:sentence-case', 'Strings/en-us/A.resw:2:sentence-case')
    }

    It 'reads the names of the project' {
        $repository = New-Repository 'names' @{ 'Page.xaml' = @('<Button Content="Join Our Discord" />') }
        Set-CheckConfigurationFile $repository @{ conventions = @{ rules = @('sentence-case'); names = @('Discord') } }
        (Get-Finding $repository).Message | Should-BeLikeString '*"Join our Discord"*' -CaseSensitive
    }

    It 'reads every label name' -ForEach @('Content', 'Header', 'Title', 'Label', 'OnContent', 'OffContent') {
        $repository = New-RuleRepository 'sentence-case' "resw-$_" @{
            'Strings/en/A.resw' = @("<data name=""X.$_"">", '  <value>all lower</value>', '</data>')
        }
        Get-Rule $repository | Should-BeCollection @('Strings/en/A.resw:2:sentence-case')
    }

    It 'leaves out a text of the menu bar of the Mac, whose key starts with MacMenu' {
        $repository = New-RuleRepository 'sentence-case' 'resw-mac-menu' @{
            'Strings/en/A.resw' = @(
                '<data name="MacMenuCheck.Header">', '  <value>Check for Updates</value>', '</data>'
                '<data name="macMenuCheck.Header">', '  <value>Check for Updates</value>', '</data>'
                '<data name="OpenMacMenu.Header">', '  <value>Open the Menu</value>', '</data>'
            )
        }
        Get-Rule $repository | Should-BeCollection @(
            'Strings/en/A.resw:5:sentence-case', 'Strings/en/A.resw:8:sentence-case')
    }

    It 'checks an English resw file by its folder or suffix only' -ForEach @(
        @{ Path = 'Strings/en/A.resw'; Reported = $true }
        @{ Path = 'Strings/en-gb/A.resw'; Reported = $true }
        @{ Path = 'Strings/en-US/A.resw'; Reported = $true }
        @{ Path = 'Strings/A.en-gb.resw'; Reported = $true }
        @{ Path = 'Strings/de-de/A.resw'; Reported = $false }
        @{ Path = 'Strings/A.resw'; Reported = $false }
    ) {
        $repository = New-RuleRepository 'sentence-case' "resw-path-$($Path.Length)-$Reported" @{
            $Path = @('<data name="X.Content">', '  <value>all lower</value>', '</data>')
        }
        @(Get-Rule $repository).Count | Should-Be ([int]$Reported)
    }

    It 'reads the texts of a resx file, whose keys name no property' {
        $repository = New-RuleRepository 'sentence-case' 'resx' @{ 'Texts.resx' = @(
                '<!--'
                '  <data name="Name1"><value>this is my long string</value></data>'
                '-->'
                '<data name="CheckForUpdates" xml:space="preserve">', '  <value>Check for Updates</value>', '</data>'
                '<data name="Fine">', '  <value>Same as the system</value>', '</data>'
                '<data name="MacMenuCheck">', '  <value>Check for Updates</value>', '</data>'
                '<data name="Unit">', '  <value>ms</value>', '  <comment>no-translate</comment>', '</data>'
                '<data name="Icon" type="System.Drawing.Bitmap, System.Drawing">', '  <value>all lower</value>', '</data>'
                '<data name="Uri">', '  <value>https://example.org/A</value>', '</data>'
            )
        }
        Get-Rule $repository | Should-BeCollection @('Texts.resx:5:sentence-case')
    }

    It 'leaves a value of an English resx file alone that the file without a language marks no-translate' {
        $repository = New-RuleRepository 'sentence-case' 'resx-source' @{
            'Texts.resx' = @(
                '<data name="Unit">', '  <value>ms</value>', '  <comment>no-translate</comment>', '</data>')
            'Texts.en-US.resx' = @(
                '<data name="Unit">', '  <value>ms</value>', '</data>'
                '<data name="Other">', '  <value>no limit</value>', '</data>')
        }
        Get-Rule $repository | Should-BeCollection @('Texts.en-US.resx:5:sentence-case')
    }

    It 'reads <Path>: <Expected>' -ForEach @(
        @{ Path = 'Texts.resx'; Expected = $true }
        @{ Path = 'Resources/My.Texts.resx'; Expected = $true }
        @{ Path = 'Texts.en.resx'; Expected = $true }
        @{ Path = 'Texts.en-GB.resx'; Expected = $true }
        @{ Path = 'Texts.de.resx'; Expected = $false }
        @{ Path = 'Texts.pt-BR.resx'; Expected = $false }
        @{ Path = 'Texts.zh-Hans-CN.resx'; Expected = $false }
        @{ Path = 'Views/Page.axaml'; Expected = $true }
        @{ Path = 'Views/Page.axaml.cs'; Expected = $false }
    ) {
        Test-SentenceCaseFile -RelativePath $Path | Should-Be $Expected
    }

    It 'reads the labels of an Avalonia view, and a text there is no label' {
        $repository = New-RuleRepository 'sentence-case' 'axaml' @{ 'Page.axaml' = @(
                '<Button Content="Open the Log" />'
                '<ToggleSwitch OnContent="all lower" OffContent="Off" />'
                '<TextBlock Text="all lower" />'
                '<Button Content="{Binding Open Title}" />'
            )
        }
        Get-Rule $repository | Should-BeCollection @('Page.axaml:1:sentence-case', 'Page.axaml:2:sentence-case')
    }

    It 'reads Text and Placeholder too in a view of MAUI' {
        $repository = New-RuleRepository 'sentence-case' 'maui' @{ 'Page.xaml' = @(
                '<ContentPage xmlns="http://schemas.microsoft.com/dotnet/2021/maui" Title="Fine title">'
                '  <Button Text="Open the Log" />'
                '  <Entry Placeholder="first line" Text="{Binding Line}" />'
                '  <Label Text=" " />'
                '</ContentPage>'
            )
        }
        Get-Rule $repository | Should-BeCollection @('Page.xaml:2:sentence-case', 'Page.xaml:3:sentence-case')
    }

    It 'reports a literal attribute of a XAML file and leaves markup extensions, sentences and other attributes' {
        $repository = New-RuleRepository 'sentence-case' 'xaml' @{ 'Page.xaml' = @(
                '<Button Content="check for updates" Header="{x:Bind Title}" />'
                '<TextBlock Text="all lower" ToolTipService.ToolTip="all lower" />'
                '<Button Content="Check for updates" />'
                '<TextBlock Label="This is a sentence." />'
                '<NavigationViewItem Content="Home Page" Title="Fine title" />'
                '<!-- <Button Content="all lower" /> -->'
            )
        }
        Get-Rule $repository | Should-BeCollection @('Page.xaml:1:sentence-case', 'Page.xaml:5:sentence-case')
    }
}

Describe 'the form of a text' {
    It 'knows an abbreviation inside a sentence: <Value> gives <Expected>' -ForEach @(
        @{ Value = 'A tool, e.g. an editor'; Expected = $null }
        @{ Value = 'A tool (i.e. an editor)'; Expected = $null }
        @{ Value = 'Tea vs. coffee'; Expected = $null }
        @{ Value = 'Tools, editors etc. more follows'; Expected = 'Tools, editors etc. More follows' }
    ) {
        Get-SentenceCaseForm -Text $Value | Should-Be $Expected
    }

    It 'leaves the first word of a text alone that may continue another one' {
        Get-SentenceCaseForm -Text 'only with your consent' -OpenStart | Should-BeNull
        Get-SentenceCaseForm -Text 'Only with Your consent' -OpenStart | Should-BeString 'Only with your consent'
    }

    It 'reads a text of a website: <Text> gives <Expected>' -ForEach @(
        @{ Text = 'Download Now'; Expected = 'Download now' }
        @{ Text = '3.1 Technical and Usage Data'; Expected = '3.1 Technical and usage data' }
        @{ Text = '2. Scope of the Policy'; Expected = '2. Scope of the policy' }
        @{ Text = 'News Feeds - Example'; Expected = 'News feeds - Example' }
        @{ Text = 'Settings - Example'; Expected = $null }
        @{ Text = 'only with your consent'; Expected = $null }
    ) {
        $found = @(Find-SentenceCaseFinding -Lines "{ ""a"": ""$Text"" }" -Extension '.json')
        $found.Count | Should-Be ($Expected ? 1 : 0)
        if ($Expected)
        {
            $found[0].Message | Should-BeLikeString "a is a label*""$Expected""*" -CaseSensitive
        }
    }

    It 'keeps the position of each word beside a protected space' {
        $lines = '<h2>&nbsp;The First&nbsp;', 'and the Second&nbsp; - Example&nbsp;</h2>'
        $found = @(Find-SentenceCaseFinding -Lines $lines -Extension '.html')
        @($found.Line) | Should-BeCollection @(1, 2)
        $found[0].Message | Should-BeLikeString '*"The first"*' -CaseSensitive
        $found[1].Message | Should-BeLikeString '*"and the second*- Example"*' -CaseSensitive
    }

    It 'accepts a text with a protected space on its last line' {
        $lines = '<p>Download now', '&nbsp;</p>'
        Find-SentenceCaseFinding -Lines $lines -Extension '.html' | Should-BeNull
    }

    It 'reports <Line>' -ForEach @(
        @{ Line = '<h2><strong>download now</strong></h2>'; Form = 'Download now' }
        @{ Line = '<button><span>save changes</span></button>'; Form = 'Save changes' }
        @{ Line = '<b :title="''Download\nNow''" />'; Form = 'Download now' }
    ) {
        $found = @(Find-SentenceCaseFinding -Lines $Line -Extension '.vue')
        $found.Count | Should-Be 1
        $found[0].Message | Should-BeLikeString "*`"$Form`"*" -CaseSensitive
    }

    It 'names the line of the wrong word, and a waiver above the tag silences it' {
        $lines = '<template>', '  <p>', '    The first line', '    and the Second one', '  </p>', '</template>'
        $repository = New-RuleRepository 'sentence-case' 'vue' @{ 'A.vue' = $lines }
        Get-Rule $repository | Should-BeCollection @('A.vue:4:sentence-case')
        $waived = @($lines[0], '  <!-- conventions-check: allow sentence-case - The name of a team -->') + $lines[1..5]
        $repository = New-RuleRepository 'sentence-case' 'vue-waived' @{ 'A.vue' = $waived }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'reads no website while the project has not switched the rule on' {
        $repository = New-Repository 'vue-off' @{ 'A.vue' = @('<h1>All The Words</h1>') }
        Get-Rule $repository | Should-BeCollection @()
    }
}
