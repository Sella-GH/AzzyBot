#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
}

Describe 'Test-Documentation.ps1' {
    BeforeAll {
        $script:Clean = New-DocsRepository (Get-CleanFile)
        $script:Dirty = New-DocsRepository (Get-DocsFile @{ 'NOTES.md' = "# T`n`n$($script:EmDash)`n" })
    }

    It 'exits with 0 and prints the OK line for a clean repository' {
        $run = Invoke-ChildScript $script:DocsScript @('-Root', $script:Clean)
        $run.ExitCode | Should-Be 0
        ($run.Line -join "`n") | Should-MatchString '(?m)^docs-check: OK, 2 files checked$'
    }

    It 'exits with 1 and prints the finding line, then the number of findings' {
        $run = Invoke-ChildScript $script:DocsScript @('-Root', $script:Dirty)
        $run.ExitCode | Should-Be 1
        ($run.Line -join "`n") | Should-MatchString '(?m)^NOTES\.md:3: \[dash\] .*\ndocs-check: 1 finding\(s\)$'
    }

    It 'checks the current location without -Root' {
        (Invoke-ChildScript $script:DocsScript -WorkingDirectory $script:Clean).ExitCode | Should-Be 0
    }

    It 'fixes the sentences with exit code 0' {
        $root = New-DocsRepository @{ 'NOTES.md' = "# T`n`nOne. Two.`n" }
        $run = Invoke-ChildScript $script:DocsScript @('-Root', $root, '-FixSentences')
        $run.ExitCode | Should-Be 0
        $run.Line | Should-BeString 'docs-check: 1 line(s) rewritten in 1 file(s)'
    }

    It 'passes the neighbours and their folders on, two of them as one string' {
        $root = New-DocsRepository (Get-DocsFile @{
                'scripts/checks.json' = '{ "documentation": { "neighbours": ["example/shop-api", "example/shop-web"] } }'
                'NOTES.md' = "# T`n`n``../shop-api/a.md`` ``../shop-web/b.md```n"
            })
        $api = New-DocsRepository @{ 'a.md' = '# A' }
        $web = New-DocsRepository @{ 'a.md' = '# A' }
        $run = Invoke-ChildScript $script:DocsScript @('-Root', $root, '-Neighbours', '-NeighbourPath', "shop-api=$api,shop-web=$web")
        $run.ExitCode | Should-Be 1
        ($run.Line -join "`n") | Should-MatchString '(?m)^NOTES\.md:3: \[neighbours\] "\.\./shop-web/b\.md" .*\ndocs-check: 1 finding\(s\)$'
    }

    It 'exits with 2 when the index cannot be written' {
        $root = New-DocsRepository @{ 'NOTES.md' = "# T`n" }
        $run = Invoke-ChildScript $script:DocsScript @('-Root', $root, '-WriteIndex')
        $run.ExitCode | Should-Be 2
        ($run.Line -join "`n") | Should-MatchString 'docs-check: the check failed: docs/README\.md does not exist or is excluded'
    }

    It 'exits with 2 for an unknown argument' {
        $run = Invoke-ChildScript $script:DocsScript @('-Bogus')
        $run.ExitCode | Should-Be 2
        $run.Line[0] | Should-BeString 'docs-check: unknown argument "-Bogus"'
    }

    It 'exits with 2 for a root that is not a directory' {
        (Invoke-ChildScript $script:DocsScript @('-Root', (Join-Path $script:Clean 'nope'))).ExitCode | Should-Be 2
    }
}
