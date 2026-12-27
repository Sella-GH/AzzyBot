#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'GitBase'
}

Describe 'Resolve-GitBase' {
    It 'takes origin/<Base> when the clone has it' {
        $repository = New-RepositoryWithOrigin 'base'
        $base = Resolve-GitBase -Path $repository -Base 'main'
        $base.Ref | Should-BeString 'origin/main'
        $base.Found | Should-BeTrue
    }

    It 'takes the local branch in a repository without a remote' {
        $base = Resolve-GitBase -Path (New-Repository 'base') -Base 'main'
        $base.Ref | Should-BeString 'main'
        $base.Found | Should-BeTrue
    }

    It 'finds nothing in a repository without a remote and without the branch' {
        (Resolve-GitBase -Path (New-Repository 'base') -Base 'other').Found | Should-BeFalse
    }

    It 'does not take the local branch when there is a remote without origin/<Base>' {
        $repository = New-RepositoryWithOrigin 'base'
        git -C $repository branch lower
        $base = Resolve-GitBase -Path $repository -Base 'lower'
        $base.Ref | Should-BeString 'origin/lower'
        $base.Found | Should-BeFalse
    }
}

Describe 'Test-GitRemote' {
    It 'tells a repository with a remote of any name from one without' {
        $repository = New-Repository 'remote'
        Test-GitRemote -Path $repository | Should-BeFalse
        git -C $repository remote add upstream (Join-Path $TestDrive 'elsewhere.git')
        Test-GitRemote -Path $repository | Should-BeTrue
    }
}
