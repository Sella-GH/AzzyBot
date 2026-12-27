#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../RecordTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckTestGraph', 'LocalCheckRecord'

    # Two folders that share a module, one that uses no script, and one that reads the repository
    $script:File = @{
        'scripts/Lib.psm1' = 'function Get-Lib { }'
        'scripts/Tool.ps1' = 'Import-Module (Join-Path $PSScriptRoot ''Lib.psm1'')'
        'tests/scripts/Alone/Alone.Tests.ps1' = 'exit 0'
        'tests/scripts/Lib/Lib.Tests.ps1' = 'Import-ScriptModule ''Lib'''
        'tests/scripts/Tool/Tool.Tests.ps1' = '$tool = Join-Path $script:Scripts ''Tool.ps1'''
        'tests/scripts/Tool/case.txt' = 'one', 'two'
        'tests/scripts/Whole/Whole.Tests.ps1' = 'Get-ChildItem -LiteralPath $script:Root'
    }

    function script:Get-OpenFolder
    {
        [CmdletBinding()]
        [OutputType([string[]])]
        param([string]$Repository, [string[]]$Folders = 'tests/scripts', [string[]]$NamedFolder = @())

        $graph = Get-LocalCheckScriptGraph -Root $Repository

        return Select-OpenTestFolder -Graph $graph -Folders $Folders -Named $NamedFolder
    }
}

Describe 'Get-CheckedFileHash' {
    It 'gives the known hash of a text' {
        Get-CheckedFileHash -Content ([System.Text.Encoding]::UTF8.GetBytes('abc')) |
            Should-BeString 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
    }

    It 'takes CRLF for LF in a text' {
        $lf = Get-CheckedFileHash -Content ([System.Text.Encoding]::UTF8.GetBytes("ä`nb`n"))
        Get-CheckedFileHash -Content ([System.Text.Encoding]::UTF8.GetBytes("ä`r`nb`r`n")) | Should-BeString $lf
    }

    It 'counts every byte of a binary file' {
        $lf = Get-CheckedFileHash -Content ([byte[]]@(0, 10))
        Get-CheckedFileHash -Content ([byte[]]@(0, 13, 10)) | Should-NotBeString $lf
    }

    It 'takes an empty file' {
        Get-CheckedFileHash -Content ([byte[]]@()) | Should-BeString 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
    }
}

Describe 'Select-OpenTestFolder' {
    It 'keeps every folder without a record' {
        Get-OpenFolder (New-Repository 'plain' $File) | Should-BeCollection @('tests/scripts')
    }

    It 'leaves out the folders whose files are as the record says, but not one that reads the repository' {
        Get-OpenFolder (New-RecordedRepository $File) | Should-BeCollection @('tests/scripts/Whole')
    }

    It 'keeps the folders that use a file with <Case>' -ForEach @(
        @{ Case = 'a change in a module of both'; Path = 'scripts/Lib.psm1'; Open = @('Lib', 'Tool', 'Whole') }
        @{ Case = 'a change in the script of one'; Path = 'scripts/Tool.ps1'; Open = @('Tool', 'Whole') }
        @{ Case = 'a change in a test'; Path = 'tests/scripts/Lib/Lib.Tests.ps1'; Open = @('Lib', 'Whole') }
        @{ Case = 'a change in the data of a test'; Path = 'tests/scripts/Tool/case.txt'; Open = @('Tool', 'Whole') }
    ) {
        $repository = New-RecordedRepository $File
        Add-Content -LiteralPath (Join-Path $repository $Path) -Value '# mine'

        Get-OpenFolder $repository | Should-BeCollection @($Open | ForEach-Object { "tests/scripts/$_" })
    }

    It 'keeps the folders that lost <Case>' -ForEach @(
        @{ Case = 'a module of both'; Path = 'scripts/Lib.psm1'; Open = @('Lib', 'Tool', 'Whole') }
        @{ Case = 'the script of one'; Path = 'scripts/Tool.ps1'; Open = @('Tool', 'Whole') }
        @{ Case = 'the data of a test'; Path = 'tests/scripts/Tool/case.txt'; Open = @('Tool', 'Whole') }
    ) {
        $repository = New-RecordedRepository $File
        Remove-Item -LiteralPath (Join-Path $repository $Path)

        Get-OpenFolder $repository | Should-BeCollection @($Open | ForEach-Object { "tests/scripts/$_" })
    }

    It 'leaves out a folder that names a file which neither the repository nor the record has' {
        $repository = New-RecordedRepository ($File + @{
                'tests/scripts/Other/Other.Tests.ps1' = 'Import-ScriptModule ''Lib'', ''NotHere'''
            })

        Get-OpenFolder $repository | Should-BeCollection @('tests/scripts/Whole')
    }

    It 'keeps a folder with a file that the record does not name' {
        $repository = New-RecordedRepository $File @{ 'tests/scripts/Lib/More.Tests.ps1' = 'exit 0' }

        Get-OpenFolder $repository | Should-BeCollection @('tests/scripts/Lib', 'tests/scripts/Whole')
    }

    It 'takes other line endings for the same file' {
        $repository = New-RecordedRepository $File
        $path = Join-Path $repository 'tests/scripts/Tool/case.txt'
        [System.IO.File]::WriteAllText($path, "one`r`ntwo`r`n")

        Get-OpenFolder $repository | Should-BeCollection @('tests/scripts/Whole')
    }

    It 'chooses among the given folders only' {
        Get-OpenFolder (New-RecordedRepository $File) @('tests/scripts/Lib', 'tests/scripts/Whole') |
            Should-BeCollection @('tests/scripts/Whole')
    }

    It 'gives no folder when all given ones were checked' {
        Get-OpenFolder (New-RecordedRepository $File) @('tests/scripts/Lib') | Should-BeCollection -Count 0
    }

    It 'keeps a folder that a path rule names' {
        Get-OpenFolder (New-RecordedRepository $File) @('tests/scripts/Lib') @('tests/scripts/Lib') |
            Should-BeCollection @('tests/scripts/Lib')
    }

    It 'keeps every folder when a test file lies outside a folder' {
        Get-OpenFolder (New-RecordedRepository $File @{ 'tests/scripts/Loose.Tests.ps1' = 'exit 0' }) |
            Should-BeCollection @('tests/scripts')
    }

    It 'keeps every folder when a script does not parse' {
        Get-OpenFolder (New-RecordedRepository $File @{ 'scripts/Broken.ps1' = 'function {' }) |
            Should-BeCollection @('tests/scripts')
    }

    It 'throws for a record with <Case>' -ForEach @(
        @{ Case = 'a mark of a merge conflict'; Text = '<<<<<<< HEAD' }
        @{ Case = 'a hash that is too short'; Text = "$('a' * 63)  docs/a.md" }
        @{ Case = 'a hash without a path'; Text = "$('a' * 64)  " }
    ) {
        $repository = New-Repository 'broken' ($File + @{ 'scripts/checked-files.sha256' = $Text })

        { Get-OpenFolder $repository } | Should-Throw -ExceptionMessage '*checked-files.sha256 has a line that is no SHA-256*'
    }
}
