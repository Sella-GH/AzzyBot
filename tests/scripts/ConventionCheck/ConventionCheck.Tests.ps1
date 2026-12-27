#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionFinding', 'ConventionRepository', 'CommentText', 'PlanRationaleRule',
    'UserTextSemicolonRule', 'CommentSemicolonRule', 'ConventionCheck'
}

Describe 'Invoke-ConventionCheck' {
    It 'reports only a line that the branch changed' {
        $repository = New-Repository 'changed' @{ 'a.cs' = @('// per step 1', 'var a = 1;') }
        Add-Content (Join-Path $repository 'a.cs') '// per step 2'
        Get-Rule $repository @{} | Should-BeCollection @('a.cs:3:plan-rationale')
        Get-Rule $repository @{ All = $true } | Should-BeCollection @('a.cs:1:plan-rationale', 'a.cs:3:plan-rationale')
    }

    It 'reads the plan rationale of <File>' -ForEach @(
        @{ File = 'a.tsx'; Line = '// per step 1' }
        @{ File = 'a.psd1'; Line = '# per step 1' }
        @{ File = 'a.csproj'; Line = '<!-- per step 1 -->' }
        @{ File = '.githooks/pre-commit'; Line = '# per step 1' }
    ) {
        $repository = New-Repository 'kinds' @{ $File = @($Line) }
        Get-Rule $repository | Should-BeString "${File}:1:plan-rationale"
    }

    It 'counts an untracked file whole' {
        $repository = New-Repository 'untracked'
        Set-RepositoryFile $repository 'new.cs' @('// per step 1')
        Get-Rule $repository @{} | Should-BeCollection @('new.cs:1:plan-rationale')
    }

    It 'reads the staged lines from the index with -Staged' {
        $repository = New-Repository 'staged'
        Set-RepositoryFile $repository 'a.cs' @('// per step 1')
        git -C $repository add a.cs
        Set-RepositoryFile $repository 'a.cs' @('// fine')
        Get-Rule $repository @{ Staged = $true } | Should-BeCollection @('a.cs:1:plan-rationale')
    }
}

Describe 'the waiver' {
    It 'silences the rule on its line and on the line below' {
        $repository = New-Repository 'waiver' @{
            'a.cs' = @(
                "// $($script:Allow) plan-rationale - quoted text", '// per step 1',
                ('var a = 1; // per step 2 ' + "// $($script:Allow) plan-rationale - quoted")
            )
        }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'takes a waiver of the spelling check for a known one, and asks it for a reason too' {
        $repository = New-Repository 'waiver-spelling' @{ 'a.cs' = @("// $($script:Allow) british-spelling - a name", "// $($script:Allow) british-spelling") }
        Get-Rule $repository | Should-BeCollection @('a.cs:2:waiver-reason')
    }

    It 'reports a waiver without a reason and a waiver for an unknown rule' {
        $repository = New-Repository 'waiver-bad' @{ 'a.cs' = @("// $($script:Allow) plan-rationale", "// $($script:Allow) no-such-rule - because") }
        Get-Rule $repository | Should-BeCollection @('a.cs:1:waiver-reason', 'a.cs:2:waiver-reason')
    }

    It 'silences nothing without a reason' {
        $repository = New-Repository 'waiver-silent' @{ 'a.cs' = @("// $($script:Allow) plan-rationale", '// per step 1') }
        Get-Rule $repository | Should-BeCollection @('a.cs:1:waiver-reason', 'a.cs:2:plan-rationale')
    }

    It 'reports a changed line below an unchanged waiver without a reason' {
        $waiver = "// $($script:Allow) plan-rationale"
        $repository = New-Repository 'waiver-old' @{ 'a.cs' = @($waiver, '// fine') }
        Set-RepositoryFile $repository 'a.cs' @($waiver, '// per step 1')
        Get-Rule $repository @{} | Should-BeCollection @('a.cs:2:plan-rationale')
    }
}

Describe 'the optional rules' {
    It 'runs <Rule> only when conventions.rules names it' -ForEach @(
        @{ Rule = 'xml-remarks'; Path = 'A.cs'; Line = @('/// <remarks>x</remarks>'); Found = 'A.cs:1:xml-remarks' }
        @{ Rule = 'xml-param-restates'; Path = 'A.cs'; Line = @('/// <param name="path">The path.</param>'); Found = 'A.cs:1:xml-param-restates' }
        @{ Rule = 'sentence-case'; Path = 'Page.xaml'; Line = @('<Button Content="all lower" />'); Found = 'Page.xaml:1:sentence-case' }
        @{ Rule = 'link-first-mention'; Path = 'a.md'; Line = @('Read `keep.txt`.'); Found = 'a.md:1:link-first-mention' }
        @{ Rule = 'project-file'; Path = 'A.csproj'; Line = @('<PreBuildEvent>a</PreBuildEvent>'); Found = 'A.csproj:1:project-file' }
        @{ Rule = 'view-style'; Path = 'Page.xaml'; Line = @('<Italic>a</Italic>'); Found = 'Page.xaml:1:view-style' }
        @{ Rule = 'view-style'; Path = 'Page.axaml'; Line = @('<A B="{ReflectionBinding C}" />'); Found = 'Page.axaml:1:view-style' }
    ) {
        $repository = New-Repository 'optional' @{ $Path = $Line }
        Get-Rule $repository | Should-BeCollection @()
        Set-CheckConfigurationFile $repository @{ conventions = @{ rules = @($Rule) } }
        Get-Rule $repository | Should-BeCollection @($Found)
    }

    It 'ends the run for <Name>' -ForEach @(
        @{ Name = 'an unknown optional rule'; Configuration = @{ rules = @('no-such-rule') } }
        @{ Name = 'a default rule in the list of optional rules'; Configuration = @{ rules = @('dash') } }
        @{ Name = 'an unknown rule in the exemptions'; Configuration = @{ exempt = @{ 'em-dash' = @('a/**') } } }
    ) {
        $repository = New-Repository 'unknown'
        Set-CheckConfigurationFile $repository @{ conventions = $Configuration }
        { Invoke-ConventionCheck -Path $repository -Base main } | Should-Throw -FullyQualifiedErrorId 'ConventionUsage'
        $run = Invoke-ChildScript $script:ConventionScript @('-Path', $repository, '-Base', 'main')
        $run.ExitCode | Should-Be 2
        ($run.Line -join ' ') | Should-BeLikeString '*Convention check failed:*checks.json*'
    }

    It 'takes a waiver above the data element of a resw value' {
        $repository = New-Repository 'resw-waiver' @{
            'Strings/en/A.resw' = @(
                "<!-- $($script:Allow) sentence-case - the unit stays lower case -->", '<data name="Unit.Header">',
                '  <value>ms</value>', '</data>'
            )
        }
        Set-CheckConfigurationFile $repository @{ conventions = @{ rules = @('sentence-case') } }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'takes a waiver of a rule that is off' {
        $repository = New-Repository 'waiver-off' @{ 'A.cs' = @("// $($script:Allow) xml-remarks - quoted") }
        Get-Rule $repository | Should-BeCollection @()
    }
}

Describe 'the diagnostics of the configuration' {
    It 'reads the strings of a descriptor only in the analyser sources' {
        $line = 'static readonly DiagnosticDescriptor Rule = new("A", "T; t", "M", "C", s, true);'
        $repository = New-Repository 'diagnostics' @{ 'analyzers/A.cs' = @($line) }
        Get-Rule $repository | Should-BeCollection @()
        Set-CheckConfigurationFile $repository @{ conventions = @{ diagnostics = @('analyzers/**') } }
        Get-Rule $repository | Should-BeCollection @('analyzers/A.cs:1:user-text-semicolon')
    }
}

Describe 'the exemptions' {
    It 'skips a path for the rule that it is exempt from and keeps the other rules' {
        $repository = New-Repository 'exempt-rule' @{
            'data/a.txt' = @("Text $($script:Dash) text")
            'data/B.cs' = @("// Text $($script:Dash) one; two.")
            'c.txt' = @("$($script:Dash)")
        }
        Set-CheckConfigurationFile $repository @{ conventions = @{ exempt = @{ dash = @('data/**') } } }
        Get-Rule $repository | Should-BeCollection @('c.txt:1:dash', 'data/B.cs:1:comment-semicolon')
    }

    It 'skips a path for every rule with *, a file of a folder that starts with a dot included' {
        $repository = New-Repository 'exempt-all' @{ 'data/.cache/B.cs' = @("// one; two $($script:Dash)") }
        Set-CheckConfigurationFile $repository @{ conventions = @{ exempt = @{ '*' = @('data/**') } } }
        $result = Invoke-ConventionCheck -Path $repository -Base main -All
        $result.Findings | Should-BeCollection @()
    }

    It 'exempts the finding of a waiver without a reason' {
        $repository = New-Repository 'exempt-waiver' @{ 'a.cs' = @("// $($script:Allow) dash") }
        Set-CheckConfigurationFile $repository @{ conventions = @{ exempt = @{ 'waiver-reason' = @('a.cs') } } }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'applies with -Staged too' {
        $repository = New-Repository 'exempt-staged'
        Set-RepositoryFile $repository 'data/a.txt' "Text $($script:Dash)"
        git -C $repository add data/a.txt
        Get-Rule $repository @{ Staged = $true } | Should-BeCollection @('data/a.txt:1:dash')
        Set-CheckConfigurationFile $repository @{ conventions = @{ exempt = @{ dash = @('data/**') } } }
        Get-Rule $repository @{ Staged = $true } | Should-BeCollection @()
    }
}
