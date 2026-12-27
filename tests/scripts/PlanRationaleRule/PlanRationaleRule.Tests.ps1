#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../ConventionTestHelpers.ps1')
    Import-ScriptModule 'ConventionFinding', 'ConventionRepository', 'CommentText', 'CSharpCodeView',
    'PlanRationaleRule', 'UserTextSemicolonRule', 'ConventionCheck'
}

Describe 'plan-rationale' {
    It 'reports <Text> in a <File> comment' -ForEach @(
        @{ File = 'a.cs'; Text = 'kept as is per'; Line = '    // kept as is per step 9' }
        @{ File = 'a.cs'; Text = 'see step'; Line = '    /// Returns the name, see step 3.' }
        @{ File = 'a.cs'; Text = 'step of the plan'; Line = 'var x = 1; // as in step 2 of the plan' }
        @{ File = 'a.cs'; Text = 'a block comment'; Line = '/* per the plan' }
        @{ File = 'a.ps1'; Text = '(step 4)'; Line = '# Restore the cache (step 4)' }
        @{ File = 'a.psm1'; Text = 'kept as-is per'; Line = '# This stays kept as-is per the review' }
        @{ File = 'a.cpp'; Text = 'per step 5'; Line = 'int a = 1; // per step 5' }
        @{ File = 'a.sh'; Text = 'left as is per'; Line = '  # left as is per the review' }
        @{ File = 'a.yml'; Text = 'per step 12'; Line = '  run: ./x # per step 12' }
        @{ File = 'a.mjs'; Text = 'according to the plan'; Line = 'const a = 1 // according to the plan' }
    ) {
        $repository = New-Repository 'plan' @{ $File = @($Line) }
        Get-Rule $repository | Should-BeCollection @("${File}:1:plan-rationale")
    }

    It 'reports a line inside a block comment' {
        $repository = New-Repository 'plan-block' @{ 'a.cs' = @('/*', ' * Fine.', ' * Done per step 9.', ' */') }
        Get-Rule $repository | Should-BeCollection @('a.cs:3:plan-rationale')
    }

    It 'leaves <Line> alone' -ForEach @(
        @{ Line = '// Step through the list.' }
        @{ Line = '// Do one step at a time.' }
        @{ Line = '// Each build step runs in order.' }
        @{ Line = '// Step 1: restore, step 2: build.' }
        @{ Line = '// The casing is kept as is, because the server compares it.' }
        @{ Line = 'var text = "see step 3";' }
        @{ Line = 'var url = "https://example.test/per-step-9"; // fine' }
    ) {
        $repository = New-Repository 'plan-clean' @{ 'a.cs' = @($Line) }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'does not read a plan step in a multi-line string of a C# file as a comment' {
        $repository = New-Repository 'plan-verbatim' @{ 'a.cs' = @('var s = @"one', '// per step 9', 'two";') }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'does not read a plan step as a comment in Markdown or JSON' {
        $repository = New-Repository 'plan-docs' @{
            'plan.md' = @('Do this per step 9 of the plan.', '# see step 3')
            'a.json' = @('{ "a": "per step 9" }')
        }
        Get-Rule $repository | Should-BeCollection @()
    }

    It 'reads the comments of <Name>' -ForEach @(
        @{ Name = 'a.ts'; Line = '// See step 7' }
        @{ Name = 'a.vue'; Line = '<!-- See step 7 -->' }
        @{ Name = 'a.py'; Line = '# See step 7' }
        @{ Name = 'a.yaml'; Line = '# See step 7' }
        @{ Name = 'a.xaml'; Line = '<!-- See step 7 -->' }
    ) {
        $repository = New-Repository 'plan-more' @{ $Name = @($Line) }
        Get-Rule $repository | Should-BeString "${Name}:1:plan-rationale"
    }

    It 'does not read a # inside a string as a comment' {
        $repository = New-Repository 'plan-hash' @{ 'a.ps1' = @('$a = ''# see step 3''', 'echo "x#per step 9"') }
        Get-Rule $repository | Should-BeCollection @()
    }
}
