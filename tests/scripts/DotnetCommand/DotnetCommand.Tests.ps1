#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'DotnetCommand'

    $script:Project = Join-Path $TestDrive 'Properties.proj'
    Set-Content -Path $script:Project -Value '<Project><PropertyGroup><Answer>42</Answer><Frameworks>net10.0;net11.0</Frameworks><Kind Condition="''$(Configuration)'' == ''Release''">release</Kind></PropertyGroup></Project>'
}

Describe 'Get-MSBuildProperty' {
    It 'returns the trimmed value of a property' {
        Get-MSBuildProperty -Project $script:Project -Name 'Answer' | Should-BeString '42' -CaseSensitive
        Get-MSBuildProperty -Project $script:Project -Name 'Frameworks' |
            Should-BeString 'net10.0;net11.0' -CaseSensitive
    }

    It 'evaluates the property for the configuration' {
        Get-MSBuildProperty -Project $script:Project -Name 'Kind' | Should-BeString '' -CaseSensitive
        Get-MSBuildProperty -Project $script:Project -Name 'Kind' -Configuration 'Release' |
            Should-BeString 'release' -CaseSensitive
    }

    It 'throws with the name of the property when dotnet fails' {
        { Get-MSBuildProperty -Project (Join-Path $TestDrive 'missing.proj') -Name 'Answer' } |
            Should-Throw -ExceptionMessage '*could not read Answer*'
    }
}
