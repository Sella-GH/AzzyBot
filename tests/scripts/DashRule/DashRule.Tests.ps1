#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionCheck', 'DashRule'
}

Describe 'dash' {
    It 'reports an em dash in <File>' -ForEach @(
        @{ File = 'docs/a.txt' }
        @{ File = 'src/A.cs' }
        @{ File = 'x.json' }
        @{ File = 'ruby.rb' }
        @{ File = 'src/Strings/en-gb/Controls.resw' }
        @{ File = 'my folder/a b.txt' }
    ) {
        $repository = New-Repository "dash-$($File.Length)" @{ $File = @("Before $($script:Dash) after") }
        Get-Rule $repository @{ All = $true } | Should-BeCollection @("${File}:1:dash")
    }

    It 'allows the em dash in the message file <File> of a locale that needs it' -ForEach @(
        @{ File = 'src/Example.App/Strings/zh-cn/Controls.resw' }
        @{ File = 'src/Example.App/Strings/ru-ru/Dialogues.resw' }
        @{ File = 'src/Example.App/Strings/uk-ua/Dialogues.resw' }
        @{ File = 'app/i18n/locales/ru-ru.json' }
        @{ File = 'app/i18n/locales/uk-ua.json' }
        @{ File = 'app/i18n/locales/zh-cn.json' }
        @{ File = 'Strings/Controls.ru-ru.resw' }
        @{ File = 'i18n/ru/messages.json' }
    ) {
        $repository = New-Repository "dash-locale-$($File.Length)" @{ $File = @("Text $($script:Dash) text") }
        Get-Rule $repository @{ All = $true } | Should-BeCollection @()
    }

    It 'allows the dashes of a licence text in <File>' -ForEach @(
        @{ File = 'scripts/licences/spdx/Example.txt' }
        @{ File = 'scripts/licences/packages/example.package.txt' }
        @{ File = 'ThirdPartyLicenses/Example.txt' }
    ) {
        $repository = New-Repository "dash-licence-$($File.Length)" @{ $File = @("2001$([char]0x2013)2002 $($script:Dash)") }
        Get-Rule $repository @{ All = $true } | Should-BeCollection @()
    }

    It 'tells the locale paths from the others: <Path> is exempt: <Exempt>' -ForEach @(
        @{ Path = 'a/zh-cn/x.resw'; Exempt = $true }
        @{ Path = 'a/ru-ru.json'; Exempt = $true }
        @{ Path = 'uk-ua.json'; Exempt = $true }
        @{ Path = 'a/ru/x.json'; Exempt = $true }
        @{ Path = 'ruby.rb'; Exempt = $false }
        @{ Path = 'runtime/x.txt'; Exempt = $false }
        @{ Path = 'docs/en-gb/x.resw'; Exempt = $false }
        @{ Path = 'ukulele.txt'; Exempt = $false }
        @{ Path = 'i18n/zh-Hans-CN/x.json'; Exempt = $true }
        @{ Path = 'i18n/messages.ru_RU.po'; Exempt = $true }
        @{ Path = 'l10n/app_ru.arb'; Exempt = $true }
        @{ Path = 'i18n/messages_zh_CN.properties'; Exempt = $true }
        @{ Path = 'i18n/guru.json'; Exempt = $false }
        @{ Path = 'src/uk-holidays/Calendar.cs'; Exempt = $false }
        @{ Path = 'scripts/uk_postcodes.py'; Exempt = $false }
        @{ Path = 'tools/zh-helper/run.ps1'; Exempt = $false }
        @{ Path = 'src/uk-holidays/data.json'; Exempt = $false }
        @{ Path = 'i18n/ru/messages.cs'; Exempt = $false }
        @{ Path = 'scripts/licences/spdx/Example.txt'; Exempt = $true }
        @{ Path = 'docs/licences.txt'; Exempt = $false }
        @{ Path = 'licences/build.ps1'; Exempt = $false }
    ) {
        Test-DashExempt -RelativePath $Path | Should-Be $Exempt
    }

    It 'reports an en dash and names it' {
        $repository = New-Repository 'en-dash' @{ 'a.txt' = @("1$([char]0x2013)3") }
        $found = Get-Finding $repository
        $found.Rule | Should-BeString 'dash'
        $found.Message | Should-BeLikeString 'An en dash (U+2013)*'
    }

    It 'leaves Markdown to the documentation check' -ForEach @('CHANGELOG.md', 'docs/a.md', 'README.MD') {
        $repository = New-Repository 'markdown-dash' @{ $_ = @("Text $($script:Dash) text") }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'silences a line with a waiver' {
        $repository = New-Repository 'dash-waiver' @{
            'a.txt' = @("$($script:Allow) dash - a quotation", "Text $($script:Dash)", "Text $($script:Dash)")
        }
        Get-Rule $repository | Should-BeCollection @('a.txt:3:dash')
    }
}
