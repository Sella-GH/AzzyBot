#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'GitOrigin'
}

Describe 'ConvertFrom-GitHubRemoteUrl' {
    It 'reads <Url> as <Expected>' -ForEach @(
        @{ Url = 'https://github.com/owner/name.git'; Expected = 'owner/name' }
        @{ Url = 'https://github.com/owner/name.dotted/'; Expected = 'owner/name.dotted' }
        @{ Url = 'https://token@github.com/owner/name'; Expected = 'owner/name' }
        @{ Url = 'git@github.com:owner/name.git'; Expected = 'owner/name' }
        @{ Url = 'ssh://git@github.com:22/owner/name.git'; Expected = 'owner/name' }
        @{ Url = 'https://example.test/owner/name.git'; Expected = '' }
        @{ Url = 'https://example.test/github.com/owner/name'; Expected = '' }
        @{ Url = ''; Expected = '' }
    ) {
        ConvertFrom-GitHubRemoteUrl -Url $Url | Should-BeString $Expected
    }
}

Describe 'Get-OriginRepository' {
    It 'reads the name from origin and is empty without one' {
        $repository = New-Repository 'origin'
        Get-OriginRepository -Root $repository | Should-BeString ''
        git -C $repository remote add origin https://github.com/owner/name.git
        Get-OriginRepository -Root $repository | Should-BeString 'owner/name'
    }
}
