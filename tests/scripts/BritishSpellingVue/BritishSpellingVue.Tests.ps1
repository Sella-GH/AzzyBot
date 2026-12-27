#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'BritishSpellingVue', 'BritishSpellingDictionary'

    # The American words of a component, as line:word
    function script:Get-Word
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$Line)

        foreach ($span in Get-VueSpellingSpan -Lines $Line)
        {
            Find-SpellingWord -Text $span.Text -Extension '.vue' -Kind $span.Kind -Hyphenated:$span.Hyphenated |
                ForEach-Object { "$($span.Line):$($_.Word)" }
        }
    }

    function script:New-Component
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$ScriptLine = @(), [string[]]$Style = @())

        return @('<template>', '  <div />', '</template>', '', '<script setup lang="ts">') + $ScriptLine + @(
            '</script>'
        ) + $Style
    }
}

Describe 'Get-VueSpellingSpan in the script block' {
    It 'reads a sentence string literal' {
        Get-Word (New-Component "const message = 'Unrecognized pre-release tag. Use rc, beta, or alpha.';") |
            Should-BeCollection @('6:Unrecognized')
    }

    It 'reads a template literal and not its holes' {
        Get-Word (New-Component 'const message = `Cannot ${unrecognized} the center`;') | Should-BeCollection @('6:center')
    }

    It 'takes a one-word literal and a quoted word in a comment for code' {
        Get-Word (New-Component "import { ref } from 'vue';", "const kind = 'center';", '// it''s a "point here" note') |
            Should-BeCollection @()
    }

    It 'passes British spelling' {
        Get-Word (New-Component "const message = 'Unrecognised pre-release tag.';") | Should-BeCollection @()
    }

    It 'takes a class list for code' {
        Get-Word (New-Component "const classes = 'flex items-center text-gray-500';") | Should-BeCollection @()
    }

    It 'reads a comment after an apostrophe in a comment' {
        Get-Word (New-Component "// it's the color of the badge", "const a = 'x';") | Should-BeCollection @('6:color')
    }

    It 'keeps a template hole with nested braces as code' {
        Get-Word (New-Component 'const message = `Selected ${items.map(({ center }) => center).join(", ")}.`;') |
            Should-BeCollection @()
    }

    It 'opens no string at a quote inside a regular expression' {
        Get-Word (New-Component 'const quotes = /["'']/g; const center = 0;') | Should-BeCollection @()
    }

    It 'takes a division for no regular expression' {
        Get-Word (New-Component "const half = total / 2; const label = 'Align to the center'; const r = x / 4;") |
            Should-BeCollection @('6:center')
    }
}

Describe 'Get-VueSpellingSpan in the style block' {
    It 'reads color in a comment and not in the property' {
        Get-Word (New-Component -Style '<style scoped>', '.a {', '  /* log-level color coding */', '  color: red;', '}', '</style>') |
            Should-BeCollection @(
                '9:color'
            )
    }

    It 'opens no comment at a URL' {
        Get-Word (New-Component -Style '<style scoped>', '.badge { background-image: url(https://example.test/color); }', '</style>') |
            Should-BeCollection @()
    }
}

Describe 'Get-VueSpellingSpan in the template' {
    It 'reads the text, also beside an interpolation, and the plain text attributes' {
        Get-Word @(
            '<template>'
            '  <!-- the favorite of it -->'
            '  <p :disabled="a > b">Analyze {{ color }} file</p>'
            '  <Field label="The behavior" :title="center" data-title="center" class="analyzing" v-if="isAnalyzing" />'
            '</template>'
        ) | Should-BeCollection @('2:favorite', '3:Analyze', '4:behavior')
    }

    It 'takes a component with identifiers only for clean' {
        Get-Word @(
            '<template>'
            '  <span class="file-analyzing" v-if="isAnalyzing">Analysing file...</span>'
            '</template>'
            '<script setup lang="ts">'
            "import { ref } from 'vue';"
            'const isAnalyzing = ref(false);'
            'function openDeleteDialog(): void {'
            '  // no-op fixture'
            '}'
            '</script>'
        ) | Should-BeCollection @()
    }
}
