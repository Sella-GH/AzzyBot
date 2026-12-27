#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionCheck', 'ProjectFileRule'
}

Describe 'Find-ProjectFileFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a build event'; Line = '<PostBuildEvent>copy a b</PostBuildEvent>'; Text = 'PostBuildEvent runs before *' }
        @{ Case = 'a target of the SDK'; Line = '<Target Name="AfterBuild">'; Text = 'The target AfterBuild replaces *' }
        @{
            Case = 'a target of the SDK behind another attribute'
            Line = '<Target Condition="true" Name="Pack" />'
            Text = 'The target Pack *'
        }
        @{ Case = 'a hook into an internal target'; Line = '<Target Name="A" BeforeTargets="Build;_Hidden" />'; Text = '_Hidden is internal *' }
        @{ Case = 'an internal property'; Line = '<A>$(_Hidden)</A>'; Text = '_Hidden is internal *' }
        @{ Case = 'an internal item'; Line = '<A Include="@(_Hidden->''%(Filename)'')" />'; Text = '_Hidden is internal *' }
        @{ Case = 'an embedded file'; Line = '<EmbeddedResource Include="words.de.txt" />'; Text = 'The embedded file words.de.txt *' }
        @{ Case = 'an embedded file beside a .resx file'; Line = '<EmbeddedResource Include="a.resx;b.txt" />'; Text = 'The embedded file b.txt *' }
        @{
            Case = 'an embedded file with a condition'
            Line = '<EmbeddedResource Condition="1 > 0" Include="a.txt"></EmbeddedResource>'
            Text = 'The embedded file a.txt *'
        }
    ) {
        $found = @(Find-ProjectFileFinding -Lines '<Project>', $Line)

        $found.Count | Should-Be 1
        $found[0].Line | Should-Be 2
        $found[0].Rule | Should-BeString 'project-file'
        $found[0].Message | Should-BeLikeString $Text -CaseSensitive
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a target with a name of its own'; Line = , '<Target Name="CopyNotes" AfterTargets="Build" />' }
        @{ Case = 'an internal name of the repository'; Line = '<A Include="@(_Own)" />', '<Target Name="B" DependsOnTargets="_Own" />' }
        @{ Case = 'an item with metadata of its own'; Line = , '<A Include="%(_Hidden.Identity)" />' }
        @{ Case = 'a .resx file'; Line = , '<EmbeddedResource Include="Text.de.resx" />' }
        @{ Case = 'an embedded file without a culture'; Line = , '<EmbeddedResource Include="a.txt" WithCulture="false" />' }
        @{ Case = 'an embedded file with its culture'; Line = , '<EmbeddedResource Include="a.txt" Culture="de" />' }
        @{
            Case = 'a culture in an element'
            Line = '<EmbeddedResource Include="a.txt">', '  <WithCulture>false</WithCulture>', '</EmbeddedResource>'
        }
        @{ Case = 'an embedded file that is taken out'; Line = , '<EmbeddedResource Remove="a.txt" />' }
        @{ Case = 'a comment'; Line = '<!-- <PreBuildEvent>', '$(_Hidden) -->' }
        @{ Case = 'an empty file'; Line = @() }
    ) {
        Find-ProjectFileFinding -Lines $Line -OwnName '_Own' | Should-BeCollection @()
    }
}

Describe 'Get-OwnBuildName' {
    It 'gives the targets, properties and items that a file defines' {
        $names = Get-OwnBuildName -Lines @(
            '<Target Name="_Target" BeforeTargets="_NotOurs">'
            '<_Property>1</_Property><_Item Include="a" />'
            '<Output TaskParameter="Lines" ItemName="_Output" /><Output PropertyName="_Exit" />'
            '<!-- <_Comment /> --><Public>$(_Read)</Public>'
        )

        $names | Should-BeCollection @('_Exit', '_Item', '_Output', '_Property', '_Target')
    }
}

Describe 'project-file' {
    It 'knows the names of the other build files and takes a waiver with its reason' {
        $repository = New-RuleRepository 'project-file' 'project-file' @{
            'Shared.props' = '<Project><PropertyGroup><_Shared>1</_Shared></PropertyGroup></Project>'
            'src/A.csproj' = @(
                '<Project><PropertyGroup><A>$(_Shared)</A>'
                '<B>$(_Hidden)</B>'
                "<!-- $($script:Allow) project-file - no public name exists, and the copy fails without it -->"
                '<C>$(_Known)</C></PropertyGroup></Project>'
            )
        }

        Get-Rule $repository | Should-BeCollection @('src/A.csproj:2:project-file')
    }
}
