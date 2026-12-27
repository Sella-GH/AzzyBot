#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheck', 'DocsCheckFiles'
}

Describe 'Get-DocsCheckMarkdownFile without git' {
    BeforeAll {
        $script:Generated = @{}
        foreach ($path in 'node_modules/p/README.md', 'src/bin/x.md', 'src/obj/x.md', 'artifacts/x.md',
            '.local/x.md', 'docs/site/_site/x.md', '.git/x.md')
        {
            $script:Generated[$path] = $script:EmDash
        }
    }

    It 'checks a real file next to them' {
        $files = Get-DocsFile $script:Generated
        $files['src/real.md'] = "$($script:EmDash)`n"
        Get-DocsFindingKey $files | Should-BeString 'src/real.md:1: [dash]'
    }

    It 'lists unique root-relative paths with forward slashes in ordinal order' {
        $root = New-DocsRepository @{
            'a.md' = 'x'
            'B.md' = 'x'
            'z/c.md' = 'x'
            'docs/Q.md' = 'x'
            'note.txt' = 'x'
            'docs/upper.MD' = 'x'
        }
        Get-DocsCheckMarkdownFile -Root $root | Should-BeCollection @('B.md', 'a.md', 'docs/Q.md', 'z/c.md')
    }

    It 'finds hidden files and folders' {
        $root = New-DocsRepository @{ '.github/x.md' = 'x'; '.hidden.md' = 'x' }
        Get-DocsCheckMarkdownFile -Root $root | Should-BeCollection @('.github/x.md', '.hidden.md')
    }
}

Describe 'Get-DocsCheckRepositoryFile' {
    It 'lists every file without git, without the generated directories' {
        $root = New-DocsRepository @{ 'a.md' = 'x'; 'src/b.cs' = 'x'; '.github/c.yml' = 'x'; 'src/obj/d.cs' = 'x' }
        Get-DocsCheckRepositoryFile -Root $root | Should-BeCollection @('.github/c.yml', 'a.md', 'src/b.cs')
    }

    It 'lists tracked and untracked files of a git work tree, without ignored and deleted ones' {
        $root = New-Repository 'every' @{ 'a.md' = 'x'; 'src/b.cs' = 'x'; 'src/gone.cs' = 'x'; '.gitignore' = "*.log`n" }
        Remove-Item -LiteralPath (Join-Path $root 'src/gone.cs')
        Set-RepositoryFile $root 'new.txt' 'x'
        Set-RepositoryFile $root 'run.log' 'x'
        Get-DocsCheckRepositoryFile -Root $root | Should-BeCollection @('.gitignore', 'a.md', 'keep.txt', 'new.txt', 'src/b.cs')
    }
}

Describe 'Get-DocsCheckMarkdownFile when git cannot be started' {
    It 'walks the folders' {
        $root = New-Repository 'nogit' @{ 'a.md' = 'x' }
        # git would list this file, and the walk leaves its folder out
        Set-RepositoryFile $root 'bin/b.md' 'x'
        $path = $env:PATH
        $env:PATH = ''
        try
        {
            Get-DocsCheckMarkdownFile -Root $root | Should-BeString 'a.md'
        }
        finally
        {
            $env:PATH = $path
        }
    }
}

Describe 'a relative root' {
    It 'is read against the location of PowerShell' {
        $root = New-DocsRepository @{ 'a.md' = 'text' }
        Push-Location -LiteralPath (Split-Path -Parent $root)
        try
        {
            $name = Split-Path -Leaf $root
            Get-DocsCheckMarkdownFile -Root $name | Should-BeString 'a.md'
            (Read-DocsCheckFile -Root $name -RelativePath 'a.md').Text | Should-BeString 'text'
        }
        finally
        {
            Pop-Location
        }
    }
}

Describe 'Get-DocsCheckMarkdownFile in a git work tree' {
    It 'lists untracked files and not ignored files' {
        $files = Get-DocsFile @{ '.gitignore' = "ignored.md`n"; 'ignored.md' = "$($script:EmDash)`n"; 'untracked.md' = "$($script:EmDash)`n" }
        $root = New-DocsRepository $files
        git -C $root init --quiet
        $LASTEXITCODE | Should-Be 0
        (Get-DocsCheckResult -Root $root -Today $script:Today).Findings.Path | Should-BeString 'untracked.md'
    }

    It 'leaves out a tracked file that is deleted in the work tree' {
        $root = New-Repository 'deleted' @{ 'a.md' = 'one'; 'b.md' = 'two' }
        Remove-Item -LiteralPath (Join-Path $root 'b.md')
        Get-DocsCheckMarkdownFile -Root $root | Should-BeString 'a.md'
    }
}

Describe 'Get-DocsCheckDocumentFile' {
    It 'leaves out the excluded globs, also below dot segments, and no other folder' {
        $root = New-DocsRepository @{
            'a.md' = 'x'
            'skeletons/README.md' = 'x'
            'vendor/.hidden/c.md' = 'x'
            'docs/d.md' = 'x'
        }
        Get-DocsCheckDocumentFile -Root $root -Exclude @('vendor/**') | Should-BeCollection @('a.md', 'docs/d.md', 'skeletons/README.md')
    }
}

Describe 'documents that are not checked' {
    BeforeAll {
        $script:Excluded = @{
            'scripts/checks.json' = '{ "documentation": { "exclude": ["docs/old/**", "skeletons/**"] } }'
            'docs/old/x.md' = "# Old $($script:EmDash)`n`n## There`n`n[gone](nope.md) One. Two.`n"
            'skeletons/README.md' = "# S`n`n[gone](nope.md) $($script:EmDash)`n"
        }
    }

    It 'are subject to no rule' {
        Get-DocsFindingKey (Get-DocsFile $script:Excluded) | Should-BeCollection @()
    }

    It 'stay link targets, with their anchors' {
        $files = Get-DocsFile $script:Excluded
        $files['README.md'] = "# R`n`n[a](docs/old/x.md#there) [b](skeletons/README.md#s) [c](docs/old/x.md#gone)`n"
        Get-DocsFinding $files | ForEach-Object { $_.Message } | Should-BeString 'anchor "#gone" not found in docs/old/x.md'
    }
}

Describe 'Read-DocsCheckFile' {
    It 'returns the text with its byte order mark and the size in bytes' {
        $root = Join-Path $TestDrive 'read'
        $null = New-Item -ItemType Directory -Path $root
        [System.IO.File]::WriteAllBytes((Join-Path $root 'a.md'), [byte[]](0xEF, 0xBB, 0xBF, 0x61, 0xE2, 0x80, 0x94))
        $file = Read-DocsCheckFile -Root $root -RelativePath 'a.md'
        $file.ByteCount | Should-Be 7
        $file.Text | Should-BeString "$([char]0xFEFF)a$($script:EmDash)"
    }
}
