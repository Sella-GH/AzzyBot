#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }
# test-graph: allow-file - The temporary repositories and the questions to the graph use the names of real scripts.

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckTestGraph', 'LocalCheckRecord'

    # A repository with the files, each given as one line of text
    function script:New-GraphRepository
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([hashtable]$File)

        return New-Repository 'graph' $File
    }

    function script:Get-Folder
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Repository, [string[]]$Changed)

        return Get-LocalCheckTestFolder -Graph (Get-LocalCheckScriptGraph -Root $Repository) -Changed $Changed
    }

    function script:Get-Dependent
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string]$Repository, [string[]]$Changed)

        return Get-LocalCheckDependent -Graph (Get-LocalCheckScriptGraph -Root $Repository) -Changed $Changed
    }
}

Describe 'Get-LocalCheckScriptGraph' {
    It 'holds the files of scripts, tests/scripts and PSScriptAnalyzerSettings.psd1 and no other file' {
        $repository = New-GraphRepository @{
            'scripts/A.psm1' = 'function A { }'
            'tests/scripts/A/A.Tests.ps1' = 'A'
            'PSScriptAnalyzerSettings.psd1' = '@{ }'
            'tests/githooks/test.sh' = 'x'
            'src/B.ps1' = 'B'
            'docs/a.md' = 'x'
        }
        $graph = Get-LocalCheckScriptGraph -Root $repository
        $graph.Valid | Should-BeTrue
        @($graph.Node.Keys | Sort-Object) | Should-BeCollection @('PSScriptAnalyzerSettings.psd1', 'scripts/A.psm1', 'tests/scripts/A/A.Tests.ps1')
    }

    It 'reads the working tree: an untracked file counts, a deleted one and an ignored one do not' {
        $repository = New-GraphRepository @{ 'scripts/Old.psm1' = 'x'; 'scripts/Kept.psm1' = 'x'; '.gitignore' = 'scripts/Ignored.psm1' }
        Remove-Item (Join-Path $repository 'scripts/Old.psm1')
        Set-RepositoryFile $repository 'scripts/New.psm1' 'x'
        Set-RepositoryFile $repository 'scripts/Ignored.psm1' 'x'
        $graph = Get-LocalCheckScriptGraph -Root $repository
        @($graph.Node.Keys | Sort-Object) | Should-BeCollection @('scripts/Kept.psm1', 'scripts/New.psm1')
    }

    It 'reads a file name with a non-ASCII character' {
        $repository = New-GraphRepository @{ 'scripts/Grüße.psm1' = 'x' }
        @((Get-LocalCheckScriptGraph -Root $repository).Node.Keys) | Should-BeCollection @('scripts/Grüße.psm1')
    }

    It 'names <Case> as a reference' -ForEach @(
        @{
            Case = 'the string of Join-Path inside Import-Module'
            Text = 'Import-Module (Join-Path $PSScriptRoot ''GitCommand.psm1'')'
            Expected = @('GitCommand.psm1')
        }
        @{
            Case = 'the string of a dot-source with Join-Path'
            Text = '. (Join-Path $PSScriptRoot ''../TestHelpers.ps1'')'
            Expected = @('TestHelpers.ps1')
        }
        @{ Case = 'the string of a dot-source'; Text = '. ./Helpers.ps1'; Expected = @('Helpers.ps1') }
        @{ Case = 'a quoted dot-source'; Text = '. ''.\sub\Helpers.ps1'''; Expected = @('Helpers.ps1') }
        @{
            Case = 'Join-Path with a variable'
            Text = '$x = Join-Path $script:Scripts ''Test-Attribution.ps1'''
            Expected = @('Test-Attribution.ps1')
        }
        @{ Case = 'a file that is no script'; Text = '$x = Join-Path $PSScriptRoot ''tool-pins.json'''; Expected = @('tool-pins.json') }
        @{ Case = 'a path with backslashes'; Text = '$x = Join-Path $root ''sub\Deep.psm1'''; Expected = @('Deep.psm1') }
        @{ Case = 'a path with slashes'; Text = '$x = Join-Path $root ''sub/Deep.psm1'''; Expected = @('Deep.psm1') }
        @{
            Case = 'the names that Import-ScriptModule takes as an array'
            Text = 'Import-ScriptModule ''DocsCheck'', ''DocsCheckLinks'''
            Expected = @('DocsCheck', 'DocsCheck.psm1', 'DocsCheckLinks', 'DocsCheckLinks.psm1')
        }
        @{
            Case = 'the name that Import-ScriptModule takes with its extension'
            Text = 'Import-ScriptModule ''GitCommand.psm1'''
            Expected = @('GitCommand.psm1')
        }
        @{
            Case = 'a reference inside a function'
            Text = 'function Get-X { Import-Module (Join-Path $PSScriptRoot ''Inner.psm1'') }'
            Expected = @('Inner.psm1')
        }
    ) {
        $repository = New-GraphRepository @{ 'scripts/A.ps1' = $Text }
        $graph = Get-LocalCheckScriptGraph -Root $repository
        @($graph.Node['scripts/A.ps1'] | Sort-Object) | Should-BeCollection @($Expected | Sort-Object)
    }

    It 'ignores <Case>' -ForEach @(
        @{ Case = 'a comment'; Text = '# Import-Module (Join-Path $PSScriptRoot ''Commented.psm1'')' }
        @{ Case = 'a string of a variable'; Text = '$x = ''Other.psm1''' }
        @{ Case = 'a string of another command'; Text = 'Write-Output ''Other.psm1''; Get-Content ''Data.json''' }
        @{ Case = 'a message'; Text = 'throw "Run scripts/Other.psm1 again"' }
        @{ Case = 'a bare module name of Import-Module'; Text = 'Import-Module Pester' }
        @{ Case = 'the string of a mock'; Text = 'Mock -ModuleName X Invoke-Thing { ''Other.psm1'' }' }
    ) {
        $repository = New-GraphRepository @{ 'scripts/A.ps1' = $Text }
        $graph = Get-LocalCheckScriptGraph -Root $repository
        $graph.Valid | Should-BeTrue
        @($graph.Node['scripts/A.ps1'] | Where-Object { $_ -ne 'Pester' }) | Should-BeCollection -Count 0
    }

    It 'does not read a file that is no PowerShell file' {
        $repository = New-GraphRepository @{ 'scripts/data.json' = 'Import-Module (Join-Path $PSScriptRoot ''X.psm1'')' }
        @((Get-LocalCheckScriptGraph -Root $repository).Node['scripts/data.json']) | Should-BeCollection -Count 0
    }

    It 'holds <Count> names of a file that imports as many modules' -ForEach @(
        @{ Count = 0; Content = 'x' }
        @{ Count = 1; Content = 'Import-Module One' }
        @{ Count = 2; Content = "Import-Module One`nImport-Module Two" }
    ) {
        $repository = New-GraphRepository @{ 'scripts/Top.ps1' = $Content }

        $graph = Get-LocalCheckScriptGraph -Root $repository

        $graph.Valid | Should-BeTrue
        $graph.Node['scripts/Top.ps1'].Count | Should-Be $Count
    }

    It 'knows a test that reads the repository through <Case>' -ForEach @(
        @{ Case = '$Root'; Text = 'Get-Content "$Root/AGENTS.md"' }
        @{ Case = '$script:Root'; Text = 'Get-ChildItem -LiteralPath $script:Root' }
        @{ Case = 'a list of the scripts'; Text = 'Get-ChildItem -LiteralPath $Scripts' }
        @{ Case = 'a script whose name is in a variable'; Text = 'Join-Path $script:Scripts $name' }
        @{ Case = 'a path that leaves the tests'; Text = 'Join-Path $PSScriptRoot ''../../../.github/a.yml''' }
        @{ Case = 'such a path with backslashes'; Text = 'Join-Path $PSScriptRoot ''..\..\..\.github\a.yml''' }
    ) {
        $repository = New-GraphRepository @{ 'tests/scripts/A/A.Tests.ps1' = $Text }

        $graph = Get-LocalCheckScriptGraph -Root $repository

        @($graph.ReadsRepository) | Should-BeCollection @('tests/scripts/A/A.Tests.ps1')
    }

    It 'sees no test that reads the repository in <Case>' -ForEach @(
        @{ Case = 'a folder of the test in $root'; File = 'tests/scripts/A/A.Tests.ps1'; Text = '$root = New-Repository; Get-Item $root' }
        @{ Case = 'a script with a constant name'; File = 'tests/scripts/A/A.Tests.ps1'; Text = 'Join-Path $Scripts ''A.psm1''' }
        @{ Case = 'the helpers beside the folder'; File = 'tests/scripts/A/A.Tests.ps1'; Text = '. (Join-Path $PSScriptRoot ''../H.ps1'')' }
        @{ Case = 'the file that sets $script:Root'; File = 'tests/scripts/H.ps1'; Text = '$script:Root = Resolve-Path ''../..''; $a = $script:Root' }
        @{ Case = 'a script'; File = 'scripts/A.ps1'; Text = 'Get-ChildItem -LiteralPath $Root' }
    ) {
        $repository = New-GraphRepository @{ $File = $Text }

        $graph = Get-LocalCheckScriptGraph -Root $repository

        @($graph.ReadsRepository) | Should-BeCollection -Count 0
    }

    It 'is not valid when a file does not parse' {
        $repository = New-GraphRepository @{ 'scripts/Broken.psm1' = 'function {'; 'scripts/Good.psm1' = 'x' }
        (Get-LocalCheckScriptGraph -Root $repository).Valid | Should-BeFalse
    }

    It 'is not valid when git cannot list the files' {
        $folder = Join-Path $TestDrive "not-a-repository-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        $null = New-Item -ItemType Directory -Path $folder
        (Get-LocalCheckScriptGraph -Root $folder).Valid | Should-BeFalse
    }
}

Describe 'Get-LocalCheckDependent' {
    BeforeAll {
        $script:Chain = @{
            'scripts/Base.psm1' = 'x'
            'scripts/Middle.psm1' = 'Import-Module (Join-Path $PSScriptRoot ''Base.psm1'')'
            'scripts/Top.ps1' = 'Import-Module (Join-Path $PSScriptRoot ''Middle.psm1'')'
            'scripts/Alone.psm1' = 'x'
            'tests/scripts/Helper.ps1' = 'x'
            'tests/scripts/One/One.Tests.ps1' = '. (Join-Path $PSScriptRoot ''../Helper.ps1'')'
            'tests/scripts/Two/Two.Tests.ps1' = '. (Join-Path $PSScriptRoot ''../Helper.ps1'')'
            'tests/scripts/Three/Three.Tests.ps1' = 'Import-ScriptModule ''Alone'''
        }
    }

    It 'reaches the changed file and the files that depend on it, transitively, sorted' {
        $repository = New-GraphRepository $script:Chain
        Get-Dependent $repository @('scripts/Base.psm1') |
            Should-BeCollection @('scripts/Base.psm1', 'scripts/Middle.psm1', 'scripts/Top.ps1')
        Get-Dependent $repository @('scripts/Middle.psm1') | Should-BeCollection @('scripts/Middle.psm1', 'scripts/Top.ps1')
        Get-Dependent $repository @('scripts/Top.ps1') | Should-BeCollection @('scripts/Top.ps1')
    }

    It 'reaches the tests that dot-source a helper' {
        $repository = New-GraphRepository $script:Chain
        Get-Dependent $repository @('tests/scripts/Helper.ps1') |
            Should-BeCollection @('tests/scripts/Helper.ps1', 'tests/scripts/One/One.Tests.ps1', 'tests/scripts/Two/Two.Tests.ps1')
    }

    It 'reaches a file through the name that Import-ScriptModule takes' {
        $repository = New-GraphRepository $script:Chain
        Get-Dependent $repository @('scripts/Alone.psm1') | Should-BeCollection @('scripts/Alone.psm1', 'tests/scripts/Three/Three.Tests.ps1')
    }

    It 'reaches the files that name a deleted file' {
        $repository = New-GraphRepository $script:Chain
        Remove-Item (Join-Path $repository 'scripts/Base.psm1')
        Get-Dependent $repository @('scripts/Base.psm1') | Should-BeCollection @('scripts/Middle.psm1', 'scripts/Top.ps1')
    }

    It 'reaches the union for several changed files' {
        $repository = New-GraphRepository $script:Chain
        Get-Dependent $repository @('scripts/Top.ps1', 'scripts/Alone.psm1') |
            Should-BeCollection @('scripts/Alone.psm1', 'scripts/Top.ps1', 'tests/scripts/Three/Three.Tests.ps1')
    }

    It 'ends in a cycle' {
        $repository = New-GraphRepository @{
            'scripts/A.psm1' = 'Import-Module (Join-Path $PSScriptRoot ''B.psm1'')'
            'scripts/B.psm1' = 'Import-Module (Join-Path $PSScriptRoot ''A.psm1'')'
        }
        Get-Dependent $repository @('scripts/A.psm1') | Should-BeCollection @('scripts/A.psm1', 'scripts/B.psm1')
    }

    It 'reaches nothing for a path of no file that anyone names' {
        $repository = New-GraphRepository $script:Chain
        Get-Dependent $repository @('docs/a.md') | Should-BeCollection -Count 0
    }
}

Describe 'Get-LocalCheckUsedFile' {
    It 'gives a file with everything that it uses, also in a circle, and nothing else' {
        $repository = New-GraphRepository @{
            'scripts/A.psm1' = 'Import-Module (Join-Path $PSScriptRoot ''B.psm1'')'
            'scripts/B.psm1' = 'Import-Module (Join-Path $PSScriptRoot ''A.psm1''); Join-Path $PSScriptRoot ''data.json'''
            'scripts/data.json' = '{}'
            'scripts/Other.psm1' = 'Import-Module (Join-Path $PSScriptRoot ''A.psm1'')'
            'tests/scripts/A/A.Tests.ps1' = 'Import-ScriptModule ''A'', ''Missing'''
        }
        $graph = Get-LocalCheckScriptGraph -Root $repository

        Get-LocalCheckUsedFile -Graph $graph -Paths 'tests/scripts/A/A.Tests.ps1' |
            Should-BeCollection @('scripts/A.psm1', 'scripts/B.psm1', 'scripts/data.json', 'tests/scripts/A/A.Tests.ps1')
    }
}

Describe 'Get-LocalCheckTestFolder' {
    BeforeAll {
        $script:Layout = @{
            'scripts/Base.psm1' = 'x'
            'scripts/Middle.psm1' = 'Import-Module (Join-Path $PSScriptRoot ''Base.psm1'')'
            'scripts/Lonely.psm1' = 'x'
            'tests/scripts/Helper.ps1' = 'x'
            'tests/scripts/Base/Base.Tests.ps1' = '. (Join-Path $PSScriptRoot ''../Helper.ps1''); Import-ScriptModule ''Base'''
            'tests/scripts/Middle/Middle.Tests.ps1' = 'Import-ScriptModule ''Middle'''
            'tests/scripts/Other/Other.Tests.ps1' = '. (Join-Path $PSScriptRoot ''../Helper.ps1'')'
        }
    }

    It 'gives the folders of the files that depend on a changed script' {
        $repository = New-GraphRepository $script:Layout
        Get-Folder $repository @('scripts/Base.psm1') | Should-BeCollection @('tests/scripts/Base', 'tests/scripts/Middle')
        Get-Folder $repository @('scripts/Middle.psm1') | Should-BeCollection @('tests/scripts/Middle')
    }

    It 'gives the folder of a changed test file' {
        $repository = New-GraphRepository $script:Layout
        Get-Folder $repository @('tests/scripts/Other/Other.Tests.ps1') | Should-BeCollection @('tests/scripts/Other')
    }

    It 'gives exactly the folders that reach a changed helper' {
        $repository = New-GraphRepository $script:Layout
        Get-Folder $repository @('tests/scripts/Helper.ps1') | Should-BeCollection @('tests/scripts/Base', 'tests/scripts/Other')
    }

    It 'gives no folder for a script that no test names' {
        $repository = New-GraphRepository $script:Layout
        Get-Folder $repository @('scripts/Lonely.psm1') | Should-BeCollection -Count 0
    }

    It 'gives the folders of several changed files once, sorted' {
        $repository = New-GraphRepository $script:Layout
        Get-Folder $repository @(
            'tests/scripts/Other/Other.Tests.ps1', 'scripts/Base.psm1', 'tests/scripts/Base/Base.Tests.ps1'
        ) | Should-BeCollection @('tests/scripts/Base', 'tests/scripts/Middle', 'tests/scripts/Other')
    }

    It 'gives the folders that read the repository, directly or through a helper, for a path outside the graph and the module of the project' {
        $repository = New-GraphRepository ($script:Layout + @{
                'scripts/LocalCheckProject.psm1' = 'x'
                'tests/scripts/Module/Module.Tests.ps1' = 'Import-ScriptModule ''LocalCheckProject'''
                'tests/scripts/Reader.ps1' = 'Get-Content (Join-Path $Root ''a.txt'')'
                'tests/scripts/Direct/Direct.Tests.ps1' = 'Get-ChildItem $Root'
                'tests/scripts/Through/Through.Tests.ps1' = '. (Join-Path $PSScriptRoot ''../Reader.ps1'')'
            })
        Get-Folder $repository @('.gitignore') | Should-BeCollection @('tests/scripts/Direct', 'tests/scripts/Through')
        Get-Folder $repository @('scripts/LocalCheckProject.psm1') |
            Should-BeCollection @('tests/scripts/Direct', 'tests/scripts/Module', 'tests/scripts/Through')
        Get-Folder $repository @('scripts/Gone.psm1') | Should-BeCollection -Count 0
    }

    It 'gives no folder for a path outside the graph when no test reads the repository' {
        Get-Folder (New-GraphRepository $script:Layout) @('.gitignore') | Should-BeCollection -Count 0
    }

    It 'leaves out a folder that does not exist any more' {
        $repository = New-GraphRepository $script:Layout
        Remove-Item -Recurse (Join-Path $repository 'tests/scripts/Other')
        Get-Folder $repository @('tests/scripts/Other/Other.Tests.ps1', 'tests/scripts/Helper.ps1') |
            Should-BeCollection @('tests/scripts/Base')
    }

    It 'gives tests/scripts, which means every folder, when a file does not parse' {
        $repository = New-GraphRepository ($script:Layout + @{ 'scripts/Broken.psm1' = 'function {' })
        Get-Folder $repository @('scripts/Lonely.psm1') | Should-BeCollection @('tests/scripts')
    }

    It 'gives tests/scripts when git cannot list the files' {
        $folder = Join-Path $TestDrive "no-git-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        $null = New-Item -ItemType Directory -Path $folder
        Get-Folder $folder @('scripts/Base.psm1') | Should-BeCollection @('tests/scripts')
    }

    It 'adds the folder of the guard for a changed <Case>, because the guard reads every test file' -ForEach @(
        @{
            Case = 'test'
            Changed = 'tests/scripts/Other/Other.Tests.ps1'
            Expected = @('tests/scripts/LocalCheckTestGraph', 'tests/scripts/Other')
        }
        @{
            Case = 'helper'
            Changed = 'tests/scripts/Helper.ps1'
            Expected = @('tests/scripts/Base', 'tests/scripts/LocalCheckTestGraph', 'tests/scripts/Other')
        }
    ) {
        $repository = New-GraphRepository ($script:Layout + @{
                'tests/scripts/LocalCheckTestGraph/LocalCheckTestGraph.Tests.ps1' = 'x'
            })
        Get-Folder $repository @($Changed) | Should-BeCollection $Expected
    }

    It 'does not add the folder of the guard for a changed <Case>' -ForEach @(
        @{ Case = 'script'; Changed = 'scripts/Base.psm1' }
        @{ Case = 'file of tests/scripts that is no PowerShell file'; Changed = 'tests/scripts/Base/data.json' }
    ) {
        $repository = New-GraphRepository ($script:Layout + @{
                'tests/scripts/LocalCheckTestGraph/LocalCheckTestGraph.Tests.ps1' = 'x'
                'tests/scripts/Base/data.json' = '{ }'
            })
        Get-Folder $repository @($Changed) | Should-NotContainCollection 'tests/scripts/LocalCheckTestGraph'
    }
}

Describe 'Find-LocalCheckHiddenName' {
    BeforeAll {
        function script:Find-Hidden
        {
            [CmdletBinding()]
            [OutputType([pscustomobject])]
            param([string]$Text)

            $repository = New-GraphRepository @{
                'scripts/Tool.ps1' = 'x'
                'scripts/Lib.psm1' = 'x'
                'scripts/pins.json' = '{ }'
                'scripts/licences/spdx/Example.txt' = 'x'
                'scripts/apps/Example.props' = 'x'
                'scripts/apps/Deep.ps1' = 'x'
                'tests/scripts/Helper.ps1' = 'x'
                'tests/scripts/A/A.Tests.ps1' = $Text
            }
            return Find-LocalCheckHiddenName -Graph (Get-LocalCheckScriptGraph -Root $repository)
        }
    }

    It 'reports <Case>' -ForEach @(
        @{ Case = 'a name in a variable'; Text = '$name = ''Tool.ps1''; & (Join-Path $script:Scripts $name)'; Expected = 'Tool.ps1' }
        @{
            Case = 'a name in a list'
            Text = 'foreach ($m in @(''Lib.psm1'')) { Import-Module (Join-Path $script:Scripts $m) }'
            Expected = 'Lib.psm1'
        }
        @{
            Case = 'a name in the data of an It'
            Text = 'It ''reads <Name>'' -ForEach @(@{ Name = ''pins.json'' }) { Get-Content (Join-Path $script:Scripts $Name) }'
            Expected = 'pins.json'
        }
        @{ Case = 'a name in the value of a hashtable'; Text = '$tool = @{ Path = ''Tool.ps1'' }'; Expected = 'Tool.ps1' }
        @{ Case = 'a path with a folder'; Text = '$path = ''scripts/Tool.ps1'''; Expected = 'scripts/Tool.ps1' }
        @{ Case = 'a name in a string with a variable'; Text = '& "$script:Scripts/Tool.ps1"'; Expected = '$script:Scripts/Tool.ps1' }
        @{
            Case = 'a built path in Join-Path'
            Text = 'Import-Module (Join-Path $script:Scripts "$name.psm1")'
            Expected = '$name.psm1'
        }
        @{ Case = 'a built path elsewhere'; Text = '$path = "$folder/$name.json"'; Expected = '$folder/$name.json' }
        @{ Case = 'a script in a subfolder'; Text = '$name = ''Deep.ps1'''; Expected = 'Deep.ps1' }
    ) {
        $hidden = Find-Hidden $Text
        $hidden | Should-BeCollection -Count 1 -ErrorAction Stop
        $hidden[0].Name | Should-BeString $Expected
        $hidden[0].File | Should-BeString 'tests/scripts/A/A.Tests.ps1'
    }

    It 'ignores <Case>' -ForEach @(
        @{ Case = 'a name in Join-Path'; Text = '$tool = Join-Path $script:Scripts ''Tool.ps1''' }
        @{ Case = 'a module name that the file also gives Import-ScriptModule'; Text = 'Import-ScriptModule ''Lib''; $module = ''Lib.psm1''' }
        @{ Case = 'a name that the file also names in Join-Path'; Text = '$tool = Join-Path $script:Scripts ''Tool.ps1''; $name = ''Tool.ps1''' }
        @{ Case = 'the title of Describe, Context and It'; Text = 'Describe ''Tool.ps1'' { Context ''Lib.psm1'' { It ''pins.json'' { } } }' }
        @{ Case = 'a tag'; Text = 'It ''runs'' -Tag ''Tool.ps1'' { }' }
        @{ Case = 'a string in the -ParameterFilter of Mock'; Text = 'Mock Invoke-Thing { } -ParameterFilter { $Script -eq ''Tool.ps1'' }' }
        @{ Case = 'a string in the -ParameterFilter of Should-Invoke'; Text = 'Should-Invoke Invoke-Thing -Times 1 -ParameterFilter:{ $Script -eq ''Tool.ps1'' }' }
        @{ Case = 'a name of a file of tests/scripts'; Text = '$path = ''Helper.ps1''' }
        @{ Case = 'a name of no file'; Text = '$path = ''Missing.ps1''' }
        @{ Case = 'a comment'; Text = '# $path = ''Tool.ps1''' }
        @{ Case = 'a file that the test writes, as the key of a hashtable'; Text = 'New-Repository ''a'' @{ ''scripts/Tool.ps1'' = ''x'' }' }
        @{ Case = 'a file that the test writes with Set-RepositoryFile'; Text = 'Set-RepositoryFile $repository ''scripts/Tool.ps1'' ''x''' }
        @{ Case = 'a built path with an extension of no file of scripts'; Text = '$path = "$folder/$name.git"' }
        @{ Case = 'a string with a variable and no extension'; Text = '$path = "$TestDrive/$name"' }
        @{ Case = 'the name of another file in a subfolder'; Text = '$path = ''Example.props''' }
        @{ Case = 'a built path with the extension of another file in a subfolder'; Text = '$path = "$TestDrive/$name.txt"' }
    ) {
        Find-Hidden $Text | Should-BeCollection -Count 0
    }

    It 'reads only the test files, sorted by file and line' {
        $repository = New-GraphRepository @{
            'scripts/Tool.ps1' = 'x'
            'scripts/Other.ps1' = '$name = ''Tool.ps1'''
            'tests/scripts/B/B.Tests.ps1' = '$name = ''Tool.ps1'''
            'tests/scripts/A/A.Tests.ps1' = "`$x = 1`n`$name = 'Tool.ps1'`n`$other = 'scripts/Tool.ps1'"
        }
        $hidden = @(Find-LocalCheckHiddenName -Graph (Get-LocalCheckScriptGraph -Root $repository))
        @($hidden | ForEach-Object { "$($_.File):$($_.Line)" }) |
            Should-BeCollection @('tests/scripts/A/A.Tests.ps1:2', 'tests/scripts/A/A.Tests.ps1:3', 'tests/scripts/B/B.Tests.ps1:1')
    }

    It 'says that a recorded test has the name of <Case> by chance' -ForEach @(
        @{ Case = 'a file that is not recorded'; Text = '$page = ''docs/README.md'''; Expected = $true }
        @{ Case = 'a file with an extension that is not recorded'; Text = '$page = "$folder/$name.md"'; Expected = $true }
        @{ Case = 'a recorded file, which is wrong'; Text = '$name = ''Tool.ps1'''; Expected = $false }
        @{ Case = 'a file with a recorded extension, which is wrong'; Text = '$name = "$folder/$name.ps1"'; Expected = $false }
    ) {
        $repository = New-GraphRepository @{
            'scripts/Tool.ps1' = 'x'
            'scripts/README.md' = 'x'
            'tests/scripts/A/A.Tests.ps1' = $Text
            'tests/scripts/B/B.Tests.ps1' = $Text
        }
        $recorded = 'scripts/Tool.ps1', 'tests/scripts/A/A.Tests.ps1'
        $hidden = @(Find-LocalCheckHiddenName -Graph (Get-LocalCheckScriptGraph -Root $repository) -Recorded $recorded)
        $hidden | Should-BeCollection -Count 2 -ErrorAction Stop
        $hidden[0].IsChance | Should-Be $Expected
        # The test of the repository itself can mean every file
        $hidden[1].IsChance | Should-BeFalse
    }
}

Describe 'Get-LocalCheckGraphProblem' {
    BeforeAll {
        function script:Find-Problem
        {
            [CmdletBinding()]
            [OutputType([string])]
            param([string[]]$Line)

            $repository = New-GraphRepository @{ 'scripts/Tool.ps1' = 'x'; 'tests/scripts/A/A.Tests.ps1' = $Line -join "`n" }
            return Get-LocalCheckGraphProblem -Graph (Get-LocalCheckScriptGraph -Root $repository)
        }
    }

    It 'accepts <Case>' -ForEach @(
        @{ Case = 'a test without a hidden name'; Line = @('$tool = Join-Path $script:Scripts ''Tool.ps1''') }
        @{ Case = 'a waiver on the line'; Line = @('$name = ''Tool.ps1'' # test-graph: allow-data - The name is an argument.') }
        @{ Case = 'a waiver on the line above'; Line = @('# test-graph: allow-data - The name is an argument.', '$name = ''Tool.ps1''') }
        @{
            Case = 'a waiver for the file'
            Line = @('# test-graph: allow-file - The cases use names of scripts.', '$x = 1', '$name = ''Tool.ps1''', '$other = ''scripts/Tool.ps1''')
        }
        @{ Case = 'the words of a waiver in a string'; Line = @('$text = ''# test-graph: allow-data''') }
    ) {
        Find-Problem $Line | Should-BeCollection -Count 0
    }

    It 'reports <Case>' -ForEach @(
        @{ Case = 'a hidden name'; Line = @('$name = ''Tool.ps1'''); Expected = 'tests/scripts/A/A.Tests.ps1:1: Tool.ps1 is out of sight of the test graph*' }
        @{
            Case = 'a waiver that matches nothing'
            Line = @('# test-graph: allow-data - The name is an argument.', '$x = 1')
            Expected = 'tests/scripts/A/A.Tests.ps1:1: the waiver matches no string any more*'
        }
        @{
            Case = 'a waiver for a file that matches nothing'
            Line = @('# test-graph: allow-file - The cases use names of scripts.')
            Expected = 'tests/scripts/A/A.Tests.ps1:1: the waiver matches no string any more*'
        }
    ) {
        $problem = @(Find-Problem $Line)
        $problem | Should-BeCollection -Count 1 -ErrorAction Stop
        $problem[0] | Should-BeLikeString $Expected
    }

    It 'reports a waiver without a reason and the name that it does not waive' {
        $problem = @(Find-Problem @('$name = ''Tool.ps1'' # test-graph: allow-data'))
        $problem | Should-BeCollection -Count 2 -ErrorAction Stop
        $problem[0] | Should-BeLikeString '*:1: the waiver has no reason*'
        $problem[1] | Should-BeLikeString '*:1: Tool.ps1 is out of sight*'
    }

    It 'reports a name two lines below a waiver' {
        Find-Problem @(
            '$a = ''Tool.ps1'' # test-graph: allow-data - The name is an argument.', '$x = 1', '$b = ''Tool.ps1'''
        ) | Should-BeLikeString '*:3: Tool.ps1 is out of sight*'
    }

    It 'accepts a name that a recorded test has by chance, with and without a waiver, and reports it in another test' {
        $line = '$page = ''README.md'''
        $repository = New-GraphRepository @{
            'scripts/README.md' = 'x'
            'tests/scripts/A/A.Tests.ps1' = $line
            'tests/scripts/B/B.Tests.ps1' = "$line # test-graph: allow-data - The page is in a repository of the test."
            'tests/scripts/C/C.Tests.ps1' = $line
        }
        $problem = @(Get-LocalCheckGraphProblem -Graph (Get-LocalCheckScriptGraph -Root $repository) -Recorded @(
                'tests/scripts/A/A.Tests.ps1', 'tests/scripts/B/B.Tests.ps1'))
        $problem | Should-BeCollection -Count 1 -ErrorAction Stop
        $problem[0] | Should-BeLikeString 'tests/scripts/C/C.Tests.ps1:1: README.md is out of sight*'
    }
}

Describe 'the graph of this repository' {
    BeforeAll {
        $script:Graph = Get-LocalCheckScriptGraph -Root $script:Root
        $script:AllFolder = @(
            Get-ChildItem -LiteralPath (Join-Path $script:Root 'tests/scripts') -Directory |
                Where-Object { Test-Path -Path (Join-Path $_.FullName '*.Tests.ps1') } | ForEach-Object {
                    "tests/scripts/$($_.Name)"
                } | Sort-Object
        )
    }

    It 'parses every file' {
        $script:Graph.Valid | Should-BeTrue
        $script:Graph.Node.Count | Should-BeGreaterThan 100
    }

    It 'sends a module of the documentation check to its folders and not to the tests of the local check' {
        $folder = Get-LocalCheckTestFolder -Graph $script:Graph -Changed @('scripts/DocsCheckLinks.psm1')
        $folder | Should-ContainCollection 'tests/scripts/DocsCheckLinks'
        $folder | Should-ContainCollection 'tests/scripts/Test-Documentation'
        $folder | Should-NotContainCollection 'tests/scripts/LocalCheckSteps'
        $folder.Count | Should-BeLessThan ($script:AllFolder.Count / 2)
    }

    It 'sends the gh module to the tests of the scripts that run gh' {
        $folder = Get-LocalCheckTestFolder -Graph $script:Graph -Changed @('scripts/GhCommand.psm1')
        $folder | Should-ContainCollection 'tests/scripts/GhCommand'
        $folder | Should-ContainCollection 'tests/scripts/Update-ToolPin'
        $folder | Should-ContainCollection 'tests/scripts/LocalCheckStatus'
        $folder | Should-NotContainCollection 'tests/scripts/DocsCheck'
    }

    It 'sends the settings of PSScriptAnalyzer to the tests of the PowerShell check' {
        Get-LocalCheckTestFolder -Graph $script:Graph -Changed @('PSScriptAnalyzerSettings.psd1') |
            Should-ContainCollection 'tests/scripts/Test-PowerShell'
    }

    It 'sends the general test helpers to every folder that loads them' {
        $loading = @(
            $script:AllFolder |
                Where-Object {
                    Select-String -Quiet -SimpleMatch -Path (Join-Path $script:Root "$_/*.Tests.ps1") -Pattern "`$PSScriptRoot '../TestHelpers.ps1'"
                }
        )
        $loading | Should-ContainCollection 'tests/scripts/LocalCheckTestGraph'
        $folder = Get-LocalCheckTestFolder -Graph $script:Graph -Changed @('tests/scripts/TestHelpers.ps1')
        $loading | Where-Object { $_ -cnotin $folder } | Should-BeCollection @()
    }

    It 'does not let the tests of the local check reach every module' {
        $folder = Get-LocalCheckTestFolder -Graph $script:Graph -Changed @('scripts/ConventionFinding.psm1')
        $folder | Should-ContainCollection 'tests/scripts/ConventionFinding'
        $folder | Should-NotContainCollection 'tests/scripts/LocalCheckRun'
        $folder | Should-NotContainCollection 'tests/scripts/DocsCheck'
    }

    It 'does not send the script of a step to the tests of the local check' {
        # test-graph: allow-data - The path is an argument, and the test does not read the file.
        $folder = Get-LocalCheckTestFolder -Graph $script:Graph -Changed @('scripts/Test-DocumentationCoverage.ps1')
        $folder | Should-ContainCollection 'tests/scripts/DocsCoverageCheck'
        $folder | Should-NotContainCollection 'tests/scripts/LocalCheckRun'
    }

    It 'has no test that hides the name of a script from the graph, and no waiver that nothing needs' {
        # The record can be missing, and a test that names it has to pass with it too
        $null = $script:Graph.Node.TryAdd('scripts/checked-files.sha256', @())
        $recorded = @((Read-CheckedFileRecord -Root $script:Root).Keys)
        $problem = @(Get-LocalCheckGraphProblem -Graph $script:Graph -Recorded $recorded)
        $problem | Should-BeCollection -Count 0 -Because ($problem -join "`n")
    }
}
