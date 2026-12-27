#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'BritishSpellingCheck'

    # The findings of a run, as path:line:word
    function script:Get-Word
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Repository, [hashtable]$Option = @{ All = $true })

        return (Invoke-SpellingCheck -Path $Repository -Base main @Option).Findings | ForEach-Object { "$($_.Path):$($_.Line):$($_.Word)" }
    }

    function script:Set-Text
    {
        [CmdletBinding()]
        param([string]$Repository, [string]$Path, [string]$Text, [System.Text.Encoding]$Encoding)

        $full = Join-Path $Repository $Path
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $full) -Force
        [System.IO.File]::WriteAllText($full, $Text, $Encoding)
    }

    function script:New-Resource
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Value)

        return "<root>`n  <data name=`"Header`">`n    <value>$Value</value>`n  </data>`n</root>`n"
    }
}

Describe 'Invoke-SpellingCheck on clean files' {
    It 'finds nothing in identifiers, code and other languages' {
        $repository = New-Repository 'clean' @{
            'clean.cs' = @(
                '// Regression: interpolation holes are code, not prose.'
                'var a = string.Create(CultureInfo.InvariantCulture, $"{value.Color.R},{value.Color.G}");'
                '[System.Text.Json.Serialization.JsonPropertyName("color")]'
                'public string? Color { get; set; }'
            )
            'clean.css' = @(
                ':root {', '  --color-brand-gold: #d4af37;', '}', '.foo {', '  text-align: center;',
                '  color: var(--color-brand-gold);', '}'
            )
            'clean.md' = @(
                '---'
                'covers: [src/App/Serialization/**, src/App/Colors.cs]'
                'superseded_by: ../Serialization/new.md'
                '---'
                'The colour of the behaviour is not checked in [Serialization/](src/App/Serialization/).'
                'Nor in [notes/color-mode.md](notes/color-mode.md) or [./notes/](./notes/).'
            )
            'locales/en-gb.json' = @(
                '{', '  "colorMode": "Light or dark colour",', '  "license": "Licence",',
                '  "organize": "Organise your favourite presets",', '  "dialog": "Open the dialog"', '}'
            )
            'locales/es-es.json' = @('{ "colorMode": "Color claro u oscuro" }')
            'settings.json' = @('{ "theme": { "description": "Customize the color of the favorite launcher" } }')
            'Strings/de-de/a.resw' = @((New-Resource 'Farbmodus (color)'))
            'Strings/en-us/a.resw' = @((New-Resource 'Color mode'))
        }
        Set-Text $repository 'Strings/en-gb/Utf16le.resw' (New-Resource 'Colour mode') ([System.Text.Encoding]::Unicode)

        Get-Word $repository | Should-BeCollection @()
    }
}

Describe 'Invoke-SpellingCheck on American prose' {
    It 'reports each word with its file and line' {
        $repository = New-Repository 'dirty' @{
            'dirty.cs' = @(
                'namespace Fixture;', '', '/// <summary>', '/// Documents the observed behavior of this method.',
                '/// </summary>'
            )
            'dirty.ts' = @('// Serializes the payload before sending it.', 'export function noop(): void {}')
            'dirty.md' = @(
                '---', 'summary: The color in this summary is found.', 'covers:', '  - src/App/Serialization/**',
                '---', 'British text only.'
            )
            'links.md' = @('The American spelling in [the color page](notes/color-mode.md) is found.')
            'locales/en-gb.json' = @('{', '  "title": "Customize the color"', '}')
            'Strings/en-gb/a.resw' = @(
                '<root>', '  <data name="Header">', '    <value>Color mode</value>',
                '    <comment>Lets the user customize the theme</comment>', '  </data>', '</root>'
            )
        }
        Set-Text $repository 'Strings/en-gb/Le.resw' (New-Resource 'Color') ([System.Text.Encoding]::Unicode)
        Set-Text $repository 'Strings/en-gb/Be.resw' (New-Resource 'Color') ([System.Text.Encoding]::BigEndianUnicode)

        Get-Word $repository | Sort-Object | Should-BeCollection @(
            'dirty.cs:4:behavior'
            'dirty.md:2:color'
            'dirty.ts:1:Serializes'
            'links.md:1:color'
            'locales/en-gb.json:2:color'
            'locales/en-gb.json:2:Customize'
            'Strings/en-gb/a.resw:3:Color'
            'Strings/en-gb/a.resw:4:customize'
            'Strings/en-gb/Be.resw:3:Color'
            'Strings/en-gb/Le.resw:3:Color'
        ) -Because 'the order of the files is that of git'
    }

    It 'writes the finding with the British word in the capitals of the American one' {
        $finding = @(Find-SpellingFinding -RelativePath 'a.md' -Lines 'Color it.')[0]

        Format-SpellingFinding -Finding $finding | Should-Be "a.md:1: british-spelling: 'Color' is American, write 'Colour'"
    }

    It 'warns about a name in place of a suggestion for every string of code' {
        $findings = @(
            Find-SpellingFinding -RelativePath 'a.cs' -Lines 'request.Headers.Add("Authorization", "a: b\nAuthorization: c");',
            '// The color'
        )

        $findings.MayBeName | Should-BeCollection @($true, $true, $false)
        Format-SpellingFinding -Finding $findings[0] | Should-BeLikeString "a.cs:1: british-spelling: 'Authorization' is American. Never change a name*"
        Format-SpellingFinding -Finding $findings[2] | Should-Be "a.cs:2: british-spelling: 'color' is American, write 'colour'"
    }

    It 'warns about a string in the script of a component, and not about its text' {
        $findings = @(
            Find-SpellingFinding -RelativePath 'a.vue' -Lines '<template><p>The behavior of it</p></template>',
            '<script setup lang="ts">', "const text = 'the behavior of it'", '</script>'
        )

        $findings.Line | Should-BeCollection @(1, 3)
        $findings.MayBeName | Should-BeCollection @($false, $true)
    }

    It 'leaves out a line that an entry of the dictionary excludes' {
        @(
            Find-SpellingFinding -RelativePath 'a.js' -Lines '// @license MIT', '// SPDX-License-Identifier: MIT', '// The license'
        ).Line | Should-BeCollection @(3)
    }
}

Describe 'the files of Invoke-SpellingCheck' {
    It 'reads each changed file as a whole, also an untracked and a renamed one' {
        $repository = New-RepositoryWithOrigin 'changed' @{
            'kept.md' = @('color')
            'edited.md' = @('color', 'two', 'three')
            'moved.md' = @('color')
        }
        git -C $repository switch --quiet --create work
        Set-RepositoryFile $repository 'edited.md' 'color', 'two', 'four'
        git -C $repository mv moved.md renamed.md
        Set-RepositoryFile $repository 'new.md' 'color'

        Get-Word $repository @{ All = $false } | Sort-Object |
            Should-BeCollection @('edited.md:1:color', 'new.md:1:color', 'renamed.md:1:color')
        (Get-Word $repository).Count | Should-Be 4
    }

    It 'skips what a build writes and a tool generates, without a configuration: <_>' -ForEach @(
        'artifacts/a.md', 'a/node_modules/b.md', 'a/.nuxt/b.md', 'a/.output/b.md', 'a/bin/b.md', 'obj/b.md',
        'a/Migrations/b.cs', 'a/b.g.cs', 'a/b.Designer.cs', 'tests/fixtures/a.md'
    ) {
        $repository = New-Repository 'generated' @{ $_ = @('// color') }

        Get-Word $repository | Should-BeCollection @()
    }

    It 'skips a licence, a notice and the code of conduct, without a configuration: <_>' -ForEach @(
        'CODE_OF_CONDUCT.md', '.github/CODE_OF_CONDUCT.md', 'LICENSE.md', 'fonts/LICENSE-Example.txt',
        'a/Example-LICENSE.txt', 'fonts/OFL.txt', 'fonts/OFL-Example.txt', 'NOTICE.txt', 'COPYING.txt',
        'THIRD-PARTY-NOTICES.md', 'a/ThirdPartyNotices.txt', 'a/ThirdPartyLicenses/Example.txt', 'tools/licences/spdx/MIT.txt'
    ) {
        $repository = New-Repository 'fixed' @{ $_ = @('color') }

        Get-Word $repository | Should-BeCollection @()
    }

    It 'reads a page of the repository about licences or notices: <_>' -ForEach @(
        'docs/license.md', 'docs/notice.md', 'docs/licences/overview.md', 'docs/third-party-actions.md',
        'docs/NOTICEBOARD.md'
    ) {
        $repository = New-Repository 'about' @{ $_ = @('color') }

        Get-Word $repository | Should-BeCollection @("${_}:1:color")
    }

    It 'skips the files of spelling.exclude' {
        $repository = New-Repository 'excluded' @{ 'vendor/a.md' = @('color'); 'a.md' = @('color') }
        Set-CheckConfigurationFile $repository @{ spelling = @{ exclude = @('vendor/**') } }

        Get-Word $repository | Should-BeCollection @('a.md:1:color')
    }

    It 'allows the words of spelling.allow in its files only' {
        $repository = New-Repository 'allowed' @{ 'theme/a.md' = @('Color and behavior'); 'b.md' = @('color') }
        Set-CheckConfigurationFile $repository @{
            spelling = @{ allow = @(@{ path = @('theme/**'); words = @('color'); reason = 'The name of a property' }) }
        }

        Get-Word $repository | Sort-Object | Should-BeCollection @('b.md:1:color', 'theme/a.md:1:behavior')
    }

    It 'silences a line under a waiver with a reason, and no other' {
        $repository = New-Repository 'waived' @{
            'a.md' = @("<!-- $Allow british-spelling - the name of the property -->", 'color', 'color', "color <!-- $Allow british-spelling -->")
        }

        Get-Word $repository | Should-BeCollection @('a.md:3:color', 'a.md:4:color')
    }

    It 'throws for a configuration that it cannot use' {
        $repository = New-Repository 'broken' @{ 'a.md' = @('x') }
        Set-CheckConfigurationFile $repository @{ spelling = @{ skip = @() } }

        { Invoke-SpellingCheck -Path $repository -Base main -All } | Should-Throw -ExceptionMessage '*unknown key spelling.skip*'
    }
}
