#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheck'
}

Describe 'Get-DocsCheckResult' {
    It 'sorts the findings by path, line and rule by code unit' {
        $files = Get-DocsFile @{
            'a.md' = "# T`n`n$($script:EmDash)`n"
            'B.md' = "# T`n`n$($script:EmDash)`n"
            'c.md' = ("`n" * 9) + "$($script:EmDash)`n$($script:EmDash)`n"
            'd.md' = "[x](nope.md) $($script:EmDash)`n"
        }
        Get-DocsFindingKey $files | Should-BeCollection @(
            'B.md:3: [dash]'
            'a.md:3: [dash]'
            'c.md:10: [dash]'
            'c.md:11: [dash]'
            'd.md:1: [dash]'
            'd.md:1: [links]'
        )
    }

    It 'sorts the line of a finding as a number, not as text' {
        $files = Get-DocsFile @{ 'n.md' = ("`n" * 1) + "$($script:EmDash)`n" + ("`n" * 7) + "$($script:EmDash)`n" }
        Get-DocsFindingKey $files | Should-BeCollection @('n.md:2: [dash]', 'n.md:10: [dash]')
    }

    It 'reads a further folder like docs/, and asks for no number in its file names' {
        $files = Get-DocsFile @{
            'scripts/checks.json' = '{ "documentation": { "folders": ["guides"] } }'
            'guides/deploy.md' = Get-FrontMatterText
            'guides/no-front-matter.md' = "# T`n"
            'guides/future.md' = Get-FrontMatterText @{ last_reviewed = '2026-12-11' }
            'guides/record.md' = Get-FrontMatterText @{ type = 'history' } "# Title`n`nOne. Two.`n"
            'other/no-front-matter.md' = "# T`n"
        }
        Get-DocsFindingKey $files | Should-BeCollection @('guides/future.md:6: [front-matter]', 'guides/no-front-matter.md:1: [front-matter]')
    }

    It 'wants the pages of a further folder in the index' {
        $files = Get-DocsFile @{
            'scripts/checks.json' = '{ "documentation": { "folders": ["guides"] } }'
            'guides/deploy.md' = Get-FrontMatterText
        }
        (Get-DocsFinding $files -KeepIndex).Message | Should-BeLikeString '*missing: ../guides/deploy.md*'
    }

    It 'throws for a further folder without a document' {
        $files = Get-DocsFile @{ 'scripts/checks.json' = '{ "documentation": { "folders": ["guide"] } }' }
        { Get-DocsFinding $files -KeepIndex } | Should-Throw -ExceptionMessage '*names the folder guide in documentation.folders*'
    }

    It 'takes the date of the clock furthest ahead of UTC as today by default' {
        $ahead = [System.TimeProvider]::System.GetUtcNow().UtcDateTime.AddHours(14)
        $tomorrow = $ahead.AddDays(1).ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
        $today = $ahead.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
        $root = New-DocsRepository (Get-DocsFile @{
                "$script:Guides/a.md" = Get-FrontMatterText @{ last_reviewed = $tomorrow }
            })
        (Get-DocsCheckResult -Root $root).Findings.Message | Should-BeString "last_reviewed $tomorrow is after today ($today)"
    }
}

Describe 'Invoke-DocsCheck' {
    BeforeAll {
        $script:Clean = New-DocsRepository (Get-CleanFile)
        $script:Dirty = New-DocsRepository (Get-DocsFile @{ 'NOTES.md' = "# T`n`n$($script:EmDash)`n" })
    }

    It 'exits with 0 and says how many files it checked' {
        $run = Invoke-DocsCheck -Root $script:Clean
        $run.ExitCode | Should-Be 0
        $run.Output | Should-BeString 'docs-check: OK, 2 files checked'
        $run.Error | Should-BeCollection @()
    }

    It 'exits with 1 and prints the finding, then the number of findings' {
        $run = Invoke-DocsCheck -Root $script:Dirty
        $run.ExitCode | Should-Be 1
        $run.Output.Count | Should-Be 2
        $run.Output[0] | Should-BeString 'NOTES.md:3: [dash] contains an em dash or an en dash'
        $run.Output[1] | Should-BeString 'docs-check: 1 finding(s)'
    }

    It 'prints a notice before the last line and keeps the exit code' {
        $long = "# T`n" + ("a`n" * 11600)
        $run = Invoke-DocsCheck -Root (New-DocsRepository (Get-DocsFile @{ 'LONG.md' = $long }))
        $run.ExitCode | Should-Be 0
        $run.Output | Should-BeCollection @(
            'LONG.md:1: [size] notice: 23204 of 25600 bytes, so split the page by subject'
            'docs-check: OK, 3 files checked'
        )

        $files = Get-DocsFile @{ 'LONG.md' = $long; 'NOTES.md' = "# T`n`n$($script:EmDash)`n" }
        $run = Invoke-DocsCheck -Root (New-DocsRepository $files)
        $run.ExitCode | Should-Be 1
        $run.Output | Should-BeCollection @(
            'NOTES.md:3: [dash] contains an em dash or an en dash'
            'LONG.md:1: [size] notice: 23204 of 25600 bytes, so split the page by subject'
            'docs-check: 1 finding(s)'
        )
    }

    It 'exits with 2 for a root that is not a directory' {
        $missing = Join-Path $script:Clean 'nope'
        $run = Invoke-DocsCheck -Root $missing
        $run.ExitCode | Should-Be 2
        $run.Error | Should-BeString "docs-check: root `"$missing`" is not a directory"
        (Invoke-DocsCheck -Root (Join-Path $script:Clean "$script:Guides/a.md")).ExitCode | Should-Be 2
    }

    It 'takes the current directory without -Root' {
        Push-Location $script:Dirty
        try
        {
            (Invoke-DocsCheck).ExitCode | Should-Be 1
        }
        finally
        {
            Pop-Location
        }
    }

    It 'resolves a relative root against the location of PowerShell and ignores a trailing slash' {
        Push-Location (Split-Path -Parent $script:Clean)
        try
        {
            $name = Split-Path -Leaf $script:Clean
            (Invoke-DocsCheck -Root $name).Output | Should-BeString 'docs-check: OK, 2 files checked'
            (Invoke-DocsCheck -Root "./$name/").ExitCode | Should-Be 0
            (Get-DocsCheckResult -Root $name).FileCount | Should-Be 2
        }
        finally
        {
            Pop-Location
        }
    }

    It 'rewrites the sentences and then the index, without checking' {
        $root = New-DocsRepository @{ 'docs/README.md' = Get-IndexText; "$script:Guides/a.md" = Get-FrontMatterText @{} "# Title`n`nOne. Two. $($script:EmDash)`n" }
        $run = Invoke-DocsCheck -Root $root -FixSentences -WriteIndex
        $run.ExitCode | Should-Be 0
        $run.Output | Should-BeCollection @('docs-check: 1 line(s) rewritten in 1 file(s)', 'docs-check: docs/README.md written')
        (Invoke-DocsCheck -Root $root -WriteIndex).Output | Should-BeString 'docs-check: docs/README.md already current'
    }

    It 'throws for a configuration that cannot be read' {
        $root = New-DocsRepository (Get-DocsFile @{ 'scripts/checks.json' = '{ "documentation": { "bogus": [] } }' })
        { Invoke-DocsCheck -Root $root } | Should-Throw -ExceptionMessage '*unknown key documentation.bogus*'
    }

    It 'leaves the sentences of a record in a further folder' {
        $root = New-DocsRepository @{
            'scripts/checks.json' = '{ "documentation": { "folders": ["guides"] } }'
            'guides/a.md' = Get-FrontMatterText @{ type = 'history' } "# Title`n`nOne. Two.`n"
        }
        (Invoke-DocsCheck -Root $root -FixSentences).Output | Should-BeString 'docs-check: 0 line(s) rewritten in 0 file(s)'
    }

    It 'prints nothing' {
        $printed = Invoke-DocsCheck -Root $script:Dirty 6>&1 5>&1 4>&1 3>&1 2>&1
        @($printed).Count | Should-Be 1
    }
}

Describe 'Invoke-DocsCheck with -Neighbours' {
    BeforeAll {
        $link = 'https://github.com/example/shop-api/blob/main/docs'
        $script:Linked = New-DocsRepository (Get-DocsFile @{
                'scripts/checks.json' = '{ "documentation": { "neighbours": ["example/shop-api"] } }'
                'NOTES.md' = "# T`n`n[a]($link/guide.md) [b]($link/gone.md)`n"
            })
        $script:Api = New-DocsRepository @{ 'docs/guide.md' = "# Guide`n" }
    }

    It 'follows no such link without the switch' {
        (Invoke-DocsCheck -Root $script:Linked).Output | Should-BeString 'docs-check: OK, 3 files checked'
    }

    It 'reports the page that a neighbour lacks' {
        $run = Invoke-DocsCheck -Root $script:Linked -Neighbours -NeighbourPath "shop-api=$script:Api"
        $run.ExitCode | Should-Be 1
        $run.Output | Should-BeCollection @(
            'NOTES.md:3: [neighbours] "https://github.com/example/shop-api/blob/main/docs/gone.md" does not exist in example/shop-api (the letter case counts)'
            'docs-check: 1 finding(s)'
        )
    }

    It 'does not call a run OK that could not check a missing neighbour' {
        $run = Invoke-DocsCheck -Root $script:Linked -Neighbours
        $run.ExitCode | Should-Be 0
        $run.Output.Count | Should-Be 2
        $run.Output[0] | Should-BeLikeString 'scripts/checks.json:1: `[neighbours`] notice: 2 link(s) and path(s) into example/shop-api were not checked, *'
        $run.Output[1] | Should-BeString 'docs-check: no finding in 3 files, but 2 link(s) and path(s) into missing neighbours were NOT checked'
    }

    It 'throws for <Name>' -ForEach @(
        @{ Name = 'a repository without neighbours'; Option = @{ Neighbours = $true }; Clean = $true; Message = '*needs the repositories in documentation.neighbours*' }
        @{ Name = 'a folder without the switch'; Option = @{ NeighbourPath = 'shop-api=.' }; Clean = $false; Message = '*needs -Neighbours*' }
        @{ Name = 'a rewrite'; Option = @{ Neighbours = $true; WriteIndex = $true }; Clean = $false; Message = '*one after the other*' }
    ) {
        $root = $Clean ? (New-DocsRepository (Get-CleanFile)) : $script:Linked
        { Invoke-DocsCheck -Root $root @Option } | Should-Throw -ExceptionMessage $Message
    }
}
