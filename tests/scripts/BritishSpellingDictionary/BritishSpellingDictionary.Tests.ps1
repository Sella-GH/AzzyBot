#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'BritishSpellingDictionary'

    function script:Get-Suggestion
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Text, [string]$Extension = '.md', [string]$Kind = 'text', [switch]$Hyphenated)

        return Find-SpellingWord -Text $Text -Extension $Extension -Kind $Kind -Hyphenated:$Hyphenated |
            ForEach-Object Suggestion
    }
}

Describe 'Get-SpellingDictionary' {
    It 'finds every word of both tiers with one expression' {
        $dictionary = Get-SpellingDictionary

        foreach ($word in $dictionary.Entry.Keys)
        {
            $dictionary.Pattern.Match("a $word b").Value | Should-Be $word
        }
        $dictionary.Entry.Count | Should-BeGreaterThan 250
    }

    It 'leaves out the words that it lists as no entries: <_>' -ForEach 'program', 'disk', 'practice', 'meter',
    'math', 'story', 'artifact' {
        (Get-SpellingDictionary).Pattern.IsMatch("a $_ b") | Should-BeFalse
    }
}

Describe 'ConvertTo-SpellingCase' {
    It 'writes <Original> as <Expected>' -ForEach @(
        @{ Original = 'color'; Expected = 'colour' }
        @{ Original = 'Color'; Expected = 'Colour' }
        @{ Original = 'COLOR'; Expected = 'COLOUR' }
    ) {
        ConvertTo-SpellingCase -Original $Original -Replacement 'colour' | Should-Be $Expected
    }
}

Describe 'Find-SpellingWord' {
    It 'finds whole words only, in any letter case' {
        Get-Suggestion 'Behavior and BEHAVIOR, not misbehaviors or my_behavior.' | Should-BeCollection @('Behaviour', 'BEHAVIOUR')
    }

    It 'reads a word of tier2 in <Extension> as <Kind>: <Found>' -ForEach @(
        @{ Extension = '.md'; Kind = 'text'; Word = 'color'; Found = $true }
        @{ Extension = '.cs'; Kind = 'string'; Word = 'color'; Found = $true }
        @{ Extension = '.json'; Kind = 'string'; Word = 'color'; Found = $true }
        @{ Extension = '.resw'; Kind = 'string'; Word = 'color'; Found = $true }
        @{ Extension = '.resx'; Kind = 'string'; Word = 'color'; Found = $true }
        @{ Extension = '.css'; Kind = 'comment'; Word = 'color'; Found = $true }
        @{ Extension = '.xaml'; Kind = 'attribute'; Word = 'color'; Found = $false }
        @{ Extension = '.axaml'; Kind = 'attribute'; Word = 'color'; Found = $false }
        @{ Extension = '.vue'; Kind = 'text'; Word = 'color'; Found = $false }
        @{ Extension = '.ps1'; Kind = 'message'; Word = 'color'; Found = $true }
        @{ Extension = '.md'; Kind = 'text'; Word = 'dialog'; Found = $true }
        @{ Extension = '.cs'; Kind = 'comment'; Word = 'dialog'; Found = $true }
        @{ Extension = '.cs'; Kind = 'string'; Word = 'dialog'; Found = $false }
        @{ Extension = '.ps1'; Kind = 'message'; Word = 'dialog'; Found = $false }
        @{ Extension = '.cs'; Kind = 'comment'; Word = 'catalog'; Found = $false }
        @{ Extension = '.md'; Kind = 'text'; Word = 'catalog'; Found = $true }
    ) {
        @(Get-Suggestion "a $Word b" $Extension $Kind) | Should-BeCollection -Count ([int]$Found)
    }

    It 'leaves out a word in capitals only where the entry asks for it' {
        Get-Suggestion 'See LICENSE and License.' | Should-BeCollection @('Licence')
        Get-Suggestion 'THE COLOR' | Should-BeCollection @('COLOUR')
    }

    It 'takes a hyphenated word for a name where only the kind of the text makes it count' {
        Get-Suggestion 'var(--color-action) and prefers-color-scheme' '.css' 'comment' | Should-BeCollection @()
        Get-Suggestion 'a multi-color design' '.md' | Should-BeCollection @('colour')
    }

    It 'takes every hyphenated word for a name in a text of names' {
        Get-Suggestion 'flex items-center text-gray-500' '.vue' 'string' -Hyphenated | Should-BeCollection @()
    }
}
