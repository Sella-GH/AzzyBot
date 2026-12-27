#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'ConventionMarkup'
}

Describe 'Get-MarkupText' {
    It 'gives <Case>' -ForEach @(
        @{ Case = 'the lines as one text'; Line = '<a>', '</a>'; Expected = "<a>`n</a>" }
        @{ Case = 'spaces for a comment'; Line = , '<a/><!-- b --><c/>'; Expected = '<a/>          <c/>' }
        @{ Case = 'spaces for a comment over two lines'; Line = '<!-- a', 'b --><c/>'; Expected = "      `n     <c/>" }
        @{ Case = 'spaces for a comment without an end'; Line = '<a/><!--', 'b'; Expected = "<a/>    `n " }
        @{ Case = 'nothing for an empty file'; Line = @(); Expected = '' }
    ) {
        Get-MarkupText -Lines $Line | Should-BeString $Expected -CaseSensitive
    }
}

Describe 'Get-MarkupLine' {
    It 'gives line <Expected> for position <Position>' -ForEach @(
        @{ Position = 0; Expected = 1 }
        @{ Position = 1; Expected = 1 }
        @{ Position = 2; Expected = 2 }
        @{ Position = 5; Expected = 4 }
    ) {
        Get-MarkupLine -Text "a`nb`n`nc" -Position $Position | Should-Be $Expected
    }
}
