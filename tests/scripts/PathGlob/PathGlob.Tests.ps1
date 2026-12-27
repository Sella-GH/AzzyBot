#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PathGlob'

    function script:Test-Glob
    {
        [CmdletBinding()]
        [OutputType([bool])]
        param([string[]]$Glob, [string]$Path)

        return Test-PathGlob -Matcher @(New-PathGlobMatcher -Globs $Glob) -Path $Path
    }
}

Describe 'Test-PathGlob' {
    It 'matches whole paths: <Path> is <Expected>' -ForEach @(
        @{ Path = 'src/Example.Library/Client.cs'; Expected = $true }
        @{ Path = 'Directory.Build.props'; Expected = $true }
        @{ Path = 'docs/Directory.Build.props'; Expected = $false }
        @{ Path = 'xa.cs'; Expected = $true }
        @{ Path = 'xab.cs'; Expected = $false }
        @{ Path = 'docs/src/a.cs'; Expected = $false }
    ) {
        Test-Glob @('src/**', '*.props', 'a/**/b.cs', 'x?.cs') $Path | Should-Be $Expected
    }

    It 'keeps the meaning of the wildcards: <Glob> on <Path> is <Expected>' -ForEach @(
        @{ Glob = '*'; Path = 'a.cs'; Expected = $true }
        @{ Glob = '*'; Path = 'a/b.cs'; Expected = $false }
        @{ Glob = '?'; Path = 'a'; Expected = $true }
        @{ Glob = '?'; Path = 'ab'; Expected = $false }
        @{ Glob = '?/b'; Path = 'a/c'; Expected = $false }
        @{ Glob = '**'; Path = 'a/b/c.cs'; Expected = $true }
        @{ Glob = 'a/**'; Path = 'a/b/c.cs'; Expected = $true }
        @{ Glob = 'a/**'; Path = 'b/a/c.cs'; Expected = $false }
        @{ Glob = '**/b.cs'; Path = 'b.cs'; Expected = $true }
        @{ Glob = '**/b.cs'; Path = 'x/y/b.cs'; Expected = $true }
        @{ Glob = '**/b.cs'; Path = 'x/yb.cs'; Expected = $false }
        @{ Glob = 'a/**/b.cs'; Path = 'a/b.cs'; Expected = $true }
        @{ Glob = 'a/**/b.cs'; Path = 'a/x/y/b.cs'; Expected = $true }
        @{ Glob = 'src/*/x.cs'; Path = 'src/a/x.cs'; Expected = $true }
        @{ Glob = 'src/*/x.cs'; Path = 'src/a/b/x.cs'; Expected = $false }
        @{ Glob = 'src/**'; Path = 'SRC/a.cs'; Expected = $false }
        @{ Glob = 'a.b'; Path = 'aXb'; Expected = $false }
    ) {
        Test-Glob @($Glob) $Path | Should-Be $Expected
    }

    It 'matches a dot segment only by a glob that names a dot' {
        Test-Glob @('tests/**') 'tests/A/.editorconfig' | Should-BeFalse
        Test-Glob @('tests/**', 'tests/**/.*') 'tests/A/.editorconfig' | Should-BeTrue
        Test-Glob @('*') '.editorconfig' | Should-BeFalse
    }

    It 'matches a dot segment by a wildcard with DotSegment, as filter-sarif does' {
        $matcher = @(New-PathGlobMatcher -Globs @('**/obj/**', 'src/*.cs') -DotSegment)
        Test-PathGlob -Matcher $matcher -Path 'src/A/obj/Release/.NETCoreApp,Version=v10.0.AssemblyAttributes.cs' |
            Should-BeTrue
        Test-PathGlob -Matcher $matcher -Path '.x/obj/a.cs' | Should-BeTrue
        Test-PathGlob -Matcher $matcher -Path 'src/.a.cs' | Should-BeTrue
        Test-PathGlob -Matcher $matcher -Path 'src/a/b.cs' | Should-BeFalse
    }

    It 'matches nothing without a glob' {
        Test-Glob @() 'a.cs' | Should-BeFalse
    }
}
