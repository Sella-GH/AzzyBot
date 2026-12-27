#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckLocation'
}

Describe 'Get-LocalCheckOtherRepository' {
    BeforeAll {
        $script:Own = New-Repository 'own' @{ 'folder/a.txt' = 'x' }
        $script:Other = New-Repository 'other' @{ 'folder/a.txt' = 'x' }
    }

    It 'names the root of another repository, also from a folder in it' {
        $name = Split-Path -Leaf $Other
        Get-LocalCheckOtherRepository -Root $Own -Location $Other | Should-BeLikeString "*/$name"
        Get-LocalCheckOtherRepository -Root $Own -Location (Join-Path $Other 'folder') | Should-BeLikeString "*/$name"
    }

    It 'accepts the repository itself, a folder in it and another worktree of the clone' {
        $worktree = "$Own-worktree"
        git -C $Own worktree add --quiet --detach $worktree 2> $null
        Get-LocalCheckOtherRepository -Root $Own -Location $Own | Should-BeEmptyString
        Get-LocalCheckOtherRepository -Root $Own -Location (Join-Path $Own 'folder') | Should-BeEmptyString
        Get-LocalCheckOtherRepository -Root $worktree -Location $Own | Should-BeEmptyString
    }

    It 'accepts a folder that belongs to no repository' {
        $plain = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'plain')).FullName
        $env:GIT_CEILING_DIRECTORIES = $TestDrive
        try
        {
            Get-LocalCheckOtherRepository -Root $Own -Location $plain | Should-BeEmptyString
        }
        finally
        {
            Remove-Item Env:GIT_CEILING_DIRECTORIES
        }
    }

    It 'takes the current folder without a location' {
        Push-Location -LiteralPath $Other
        try
        {
            Get-LocalCheckOtherRepository -Root $Own | Should-BeLikeString "*/$(Split-Path -Leaf $Other)"
        }
        finally
        {
            Pop-Location
        }
    }
}
