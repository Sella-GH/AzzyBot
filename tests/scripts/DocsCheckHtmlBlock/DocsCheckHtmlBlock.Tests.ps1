#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'DocsCheckHtmlBlock'
}

Describe 'Open-DocsCheckHtmlBlock' {
    It 'opens a block for <Line>' -ForEach @(
        @{ Line = '<div>' }
        @{ Line = '- <details>' }
        @{ Line = '> <pre>' }
        @{ Line = '<!-- open' }
        @{ Line = '<custom-tag>' }
    ) {
        $block = New-DocsCheckHtmlBlock
        Open-DocsCheckHtmlBlock -Block $block -Line $Line | Should-BeTrue
        $block.Close | Should-NotBeNull
    }

    It 'does not let a tag of its own interrupt a paragraph' {
        Open-DocsCheckHtmlBlock -Block (New-DocsCheckHtmlBlock) -Line '<custom-tag>' -Previous 'Text.' | Should-BeFalse
        Open-DocsCheckHtmlBlock -Block (New-DocsCheckHtmlBlock) -Line '<div>' -Previous 'Text.' | Should-BeTrue
    }

    It 'opens nothing for text' {
        Open-DocsCheckHtmlBlock -Block (New-DocsCheckHtmlBlock) -Line 'a < b' | Should-BeFalse
    }
}

Describe 'a block' {
    It 'ends a tag block at a blank line and a pre block at its end tag' {
        $block = New-DocsCheckHtmlBlock
        $null = Open-DocsCheckHtmlBlock -Block $block -Line '<div>'
        Step-DocsCheckHtmlBlock -Block $block -Line 'text'
        Test-DocsCheckHtmlBlock -Block $block -Line 'more' | Should-BeTrue
        Step-DocsCheckHtmlBlock -Block $block -Line ''
        Test-DocsCheckHtmlBlock -Block $block -Line 'after' | Should-BeFalse

        $null = Open-DocsCheckHtmlBlock -Block $block -Line '<pre>'
        Step-DocsCheckHtmlBlock -Block $block -Line ''
        Test-DocsCheckHtmlBlock -Block $block -Line 'x' | Should-BeTrue
        Step-DocsCheckHtmlBlock -Block $block -Line '</PRE>'
        Test-DocsCheckHtmlBlock -Block $block -Line 'x' | Should-BeFalse
    }

    It 'ends with the quote or the list item that holds it' {
        $block = New-DocsCheckHtmlBlock
        $null = Open-DocsCheckHtmlBlock -Block $block -Line '> <pre>'
        Test-DocsCheckHtmlBlock -Block $block -Line '> x' | Should-BeTrue
        Test-DocsCheckHtmlBlock -Block $block -Line 'x' | Should-BeFalse

        $null = Open-DocsCheckHtmlBlock -Block $block -Line '- <pre>'
        Test-DocsCheckHtmlBlock -Block $block -Line '  x' | Should-BeTrue
        Test-DocsCheckHtmlBlock -Block $block -Line 'x' | Should-BeFalse
    }

    It 'is reset by a line that is no text only when a blank line would end it' {
        $block = New-DocsCheckHtmlBlock
        $null = Open-DocsCheckHtmlBlock -Block $block -Line '<div>'
        Reset-DocsCheckHtmlBlock -Block $block
        $block.Close | Should-BeNull
        $null = Open-DocsCheckHtmlBlock -Block $block -Line '<pre>'
        Reset-DocsCheckHtmlBlock -Block $block
        $block.Close | Should-NotBeNull
    }
}

Describe 'Remove-DocsCheckContainer' {
    It 'removes nested quote and list prefixes' {
        Remove-DocsCheckContainer '> - 1. text' | Should-BeString 'text'
    }
}
