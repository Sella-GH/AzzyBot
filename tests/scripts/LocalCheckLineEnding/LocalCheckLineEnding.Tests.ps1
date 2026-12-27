#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckLineEnding'
}

Describe 'Get-LineEndingProblem' {
    BeforeEach {
        $script:Repository = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:Repository
        git -C $script:Repository init --quiet
        git -C $script:Repository config core.autocrlf false

        # Stores a file with the first content and leaves the second one in the working copy
        function script:Set-File
        {
            [CmdletBinding()]
            param([string]$Path, [string]$Stored, [string]$Working = $Stored)

            $full = Join-Path $script:Repository $Path
            [System.IO.File]::WriteAllText($full, $Stored)
            git -C $script:Repository add -- $Path 2> $null
            [System.IO.File]::WriteAllText($full, $Working)
        }
    }

    It 'finds <Name>' -ForEach @(
        @{ Name = 'LF where CRLF is wanted'; Attribute = '*.txt text eol=crlf'; Working = "a`nb`n"; Expected = '*working copy has LF, and .gitattributes says CRLF*' }
        @{ Name = 'CRLF where LF is wanted'; Attribute = '*.txt text eol=lf'; Working = "a`r`nb`r`n"; Expected = '*working copy has CRLF, and .gitattributes says LF*' }
        @{ Name = 'mixed line endings where Git chooses'; Attribute = '* text=auto'; Working = "a`r`nb`n"; Expected = '*working copy has mixed line endings. Delete*' }
        @{
            Name = 'mixed line endings where CRLF is wanted'
            Attribute = '*.txt text eol=crlf'
            Working = "a`r`nb`n"
            Expected = '*mixed line endings, and .gitattributes says CRLF*'
        }
    ) {
        Set-File '.gitattributes' "$Attribute`n"
        Set-File 'a file ä.txt' "a`nb`n" $Working
        $problems = @(Get-LineEndingProblem -Root $script:Repository)
        $problems.Count | Should-Be 1
        $problems[0] | Should-BeLikeString "a file ä.txt: $Expected"
    }

    It 'finds a file that was stored with <Name> before .gitattributes came' -ForEach @(
        @{ Name = 'CRLF'; Stored = "a`r`nb`r`n" }
        @{ Name = 'mixed line endings'; Stored = "a`r`nb`n" }
    ) {
        Set-File 'a.txt' $Stored
        Set-File '.gitattributes' "* text=auto`n"
        Get-LineEndingProblem -Root $script:Repository | Should-BeLikeString "a.txt: the repository holds it with $Name*--renormalize*"
    }

    It 'passes <Name>' -ForEach @(
        @{ Name = 'a file that is stored byte for byte'; Attribute = '* -text'; Content = "a`r`nb`n" }
        @{ Name = 'a file without an attribute'; Attribute = '*.md text'; Content = "a`r`nb`r`n" }
        @{ Name = 'a binary file'; Attribute = '* text=auto'; Content = "a`0b`r`nc`n" }
        @{ Name = 'a file without a line ending'; Attribute = '*.txt text eol=crlf'; Content = 'a' }
        @{ Name = 'CRLF in the working copy where Git chooses'; Attribute = '* text=auto'; Content = "a`r`nb`r`n" }
    ) {
        Set-File '.gitattributes' "$Attribute`n"
        Set-File 'a.txt' $Content
        Get-LineEndingProblem -Root $script:Repository | Should-BeCollection @()
    }

    It 'passes a deleted file' {
        Set-File '.gitattributes' "*.txt text eol=lf`n"
        Set-File 'a.txt' "a`n"
        Remove-Item -LiteralPath (Join-Path $script:Repository 'a.txt')
        Get-LineEndingProblem -Root $script:Repository | Should-BeCollection @()
    }

    It 'fails outside a repository' {
        $folder = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $folder
        try
        {
            { Get-LineEndingProblem -Root $folder } | Should-Throw -ExceptionMessage 'git ls-files --eol failed*'
        }
        finally
        {
            Remove-Item -LiteralPath $folder -Recurse -Force
        }
    }
}
