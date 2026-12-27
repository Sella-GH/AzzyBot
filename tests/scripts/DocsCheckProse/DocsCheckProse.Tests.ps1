#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../DocsCheckTestHelpers.ps1')
    Import-ScriptModule 'DocsCheck'

    # A file of exactly the number of bytes
    function script:Get-PaddedText
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([int]$Size)

        return "# T`n" + ("a`n" * [math]::Floor(($Size - 4) / 2))
    }
}

Describe 'size' {
    It 'allows AGENTS.md up to 8192 bytes' {
        Get-DocsFindingKey (Get-DocsFile @{ 'AGENTS.md' = Get-PaddedText 8192 }) | Should-BeCollection @()
        Get-DocsFindingKey (Get-DocsFile @{ 'AGENTS.md' = Get-PaddedText 8200 }) | Should-BeString 'AGENTS.md:1: [size]'
    }

    It 'allows another file up to 25600 bytes' {
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = Get-PaddedText 25600 }) | Should-BeCollection @()
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = Get-PaddedText 25610 }) | Should-BeString 'NOTES.md:1: [size]'
    }

    It 'has no limit for the changelog in the root' {
        Get-DocsFindingKey (Get-DocsFile @{ 'CHANGELOG.md' = Get-PaddedText 60000 }) | Should-BeCollection @()
        Get-DocsFindingKey (Get-DocsFile @{ 'src/CHANGELOG.md' = Get-PaddedText 25610 }) | Should-BeString 'src/CHANGELOG.md:1: [size]'
    }

    It 'counts the bytes of the file and not the characters' {
        $text = "# T`n" + ("a $($script:EmDash)`n" * 5000)
        $finding = Get-DocsFinding (Get-DocsFile @{ 'NOTES.md' = $text }) | Where-Object { $_.Rule -ceq 'size' }
        $finding.Message | Should-BeString '30004 bytes exceed the limit of 25600'
    }

    It 'does not count the generated part of the index' {
        $block = "<!-- docs-index:start -->`n$(Get-PaddedText 25600)<!-- docs-index:end -->`n"
        $sizeOf = { param($text) @(
                Get-DocsFindingKey (Get-DocsFile @{ 'docs/README.md' = $text }) | Where-Object { $_ -like '*size*' }
            ) }

        & $sizeOf "# Index`n`n$block" | Should-BeCollection @()
        & $sizeOf "$(Get-PaddedText 25590)$block" | Should-BeString 'docs/README.md:1: [size]'
    }

    It 'words the finding and counts a byte order mark' {
        $root = New-DocsRepository (Get-DocsFile)
        $bytes = @(0xEF, 0xBB, 0xBF) + [System.Text.Encoding]::UTF8.GetBytes((Get-PaddedText 8190))
        [System.IO.File]::WriteAllBytes((Join-Path $root 'AGENTS.md'), [byte[]]$bytes)
        $finding = (Get-DocsCheckResult -Root $root -Today $script:Today).Findings
        $finding.Message | Should-BeString '8193 bytes exceed the limit of 8192'
    }
}

Describe 'the notice for a long page' {
    BeforeAll {
        # The notices of a check of one file
        function script:Get-NoticeOf
        {
            [CmdletBinding()]
            [OutputType([pscustomobject])]
            param([string]$Path, [string]$Text)

            return (Get-DocsCheckResult -Root (New-DocsRepository @{ $Path = $Text }) -Today $script:Today).Notices
        }
    }

    It 'comes for <Path> from <First> bytes on and not before' -ForEach @(
        @{ Path = 'NOTES.md'; First = 23040; Limit = 25600 }
        @{ Path = 'AGENTS.md'; First = 7374; Limit = 8192 }
    ) {
        Get-NoticeOf $Path (Get-PaddedText ($First - 2)) | Should-BeCollection @()
        $notice = Get-NoticeOf $Path (Get-PaddedText $First)
        "$($notice.Path):$($notice.Line): [$($notice.Rule)] $($notice.Message)" |
            Should-BeString "${Path}:1: [size] notice: $First of $Limit bytes, so split the page by subject"
        @(Get-NoticeOf $Path (Get-PaddedText $Limit)).Count | Should-Be 1
    }

    It 'gives way to the finding over the limit' {
        Get-NoticeOf 'NOTES.md' (Get-PaddedText 25602) | Should-BeCollection @()
    }

    It 'does not count the generated part of the index' {
        $block = "<!-- docs-index:start -->`n$(Get-PaddedText 23040)<!-- docs-index:end -->`n"
        Get-NoticeOf 'docs/README.md' "# Index`n`n$block" | Should-BeCollection @()
    }

    It 'does not come for the changelog' {
        Get-NoticeOf 'CHANGELOG.md' (Get-PaddedText 25600) | Should-BeCollection @()
    }

    It 'leaves out a history document' {
        $record = Get-FrontMatterText @{ type = 'history' } (Get-PaddedText 23040)
        Get-NoticeOf "$script:Guides/a.md" $record | Should-BeCollection @()
    }
}

Describe 'line-length' {
    BeforeAll {
        $script:Long = 'x' * 401
    }

    It 'allows 400 characters and reports 401' {
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = "# T`n`n$('x' * 400)`n"; 'a.md' = '' }) |
            Should-BeCollection @()
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = "# T`n`n$($script:Long)`n" }) | Should-BeString 'NOTES.md:3: [line-length]'
        (Get-DocsFinding (Get-DocsFile @{ 'NOTES.md' = "# T`n`n$($script:Long)`n" })).Message | Should-BeString 'line has 401 characters, the limit is 400'
    }

    It 'allows table rows and fences' {
        $text = "# T`n`n| $($script:Long) |`n`n$($script:Fence)`n$($script:Long)`n$($script:Fence)`n"
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = $text }) | Should-BeCollection @()
    }

    It 'allows a long line in <Name>' -ForEach @(
        @{ Name = 'indented code'; Line = 'a', '', '    <long>' }
        @{ Name = 'a fence behind a block quote'; Line = '> ```', '> <long>', '> ```' }
        @{ Name = 'a fence in a list item'; Line = '- ```', '  <long>', '  ```' }
        @{ Name = 'a table without outer pipes'; Line = 'a | b', '---|---', '<long> | c' }
        @{ Name = 'a table in a block quote'; Line = '> a | b', '> ---|---', '> <long> | c' }
    ) {
        $text = "# T`n`n$((@($Line) -replace '<long>', $script:Long) -join "`n")`n"
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = $text }) | Should-BeCollection @()
    }

    It 'reports a long line of prose below the blank line that ends a table' {
        $text = "# T`n`na | b`n---|---`n`n$($script:Long)`n"
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = $text }) | Should-BeString 'NOTES.md:6: [line-length]'
    }

    It 'counts characters and not bytes or UTF-16 units' {
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = "# T`n`n$($script:Emoji * 400)`n" }) | Should-BeCollection @()
        (Get-DocsFinding (Get-DocsFile @{ 'NOTES.md' = "# T`n`n$($script:Emoji * 401)`n" })).Message | Should-BeString 'line has 401 characters, the limit is 400'
    }

    It 'does not count a line break of CRLF' {
        $text = "# T`r`n`r`n$('x' * 400)`r`n"
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = $text }) | Should-BeCollection @()
    }
}

Describe 'the covers line of the front matter' {
    BeforeAll {
        $script:Long = 'x' * 401
        $script:PathList = "[$((1..60 | ForEach-Object { "src/area-$_/**" }) -join ', ')]"
    }

    It 'may be longer than 400 characters' {
        $text = "---`ncovers: $($script:PathList)`n---`n`n# T`n"
        Get-DocsFindingKey (Get-DocsFile @{ 'src/NOTES.md' = $text }) | Should-BeCollection @()
    }

    It 'leaves every other line of the front matter under the limit' {
        $text = "---`nsummary: $($script:Long)`ncovers: $($script:PathList)`ncovers_too: $($script:Long)`n---`n`n# T`n"
        Get-DocsFindingKey (Get-DocsFile @{ 'src/NOTES.md' = $text }) |
            Should-BeCollection 'src/NOTES.md:2: [line-length]', 'src/NOTES.md:4: [line-length]'
    }

    It 'is no exception below the front matter' {
        $text = "---`ntitle: T`n---`n`ncovers: $($script:PathList)`n"
        Get-DocsFindingKey (Get-DocsFile @{ 'src/NOTES.md' = $text }) | Should-BeString 'src/NOTES.md:5: [line-length]'
    }
}

Describe 'dash' {
    It 'reports an em dash and an en dash everywhere, also in fences and front matter' {
        $text = "# T`n`na $($script:EmDash) b`n`n$($script:Fence)`n$($script:EnDash)`n$($script:Fence)`n"
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = $text }) | Should-BeCollection @('NOTES.md:3: [dash]', 'NOTES.md:6: [dash]')
        (Get-DocsFinding (Get-DocsFile @{ 'NOTES.md' = $text }))[0].Message | Should-BeString 'contains an em dash or an en dash'
        Get-DocsFindingKey (Get-DocsFile @{
                "$script:Guides/a.md" = Get-FrontMatterText @{ summary = "A $($script:EnDash) b." }
            }) | Should-ContainCollection 'docs/300-guides/a.md:4: [dash]'
    }

    It 'leaves the hyphen alone' {
        Get-DocsFindingKey (Get-DocsFile @{ 'NOTES.md' = "# T`n`na - b -- c`n" }) | Should-BeCollection @()
    }
}

Describe 'history documents' {
    BeforeAll {
        $script:Record = "# Title`n`nOne. Two. $($script:EmDash) $('x' * 401)`n" + ("a`n" * 13000) + "[gone](nope.md)`n"
    }

    It 'are exempt from dash, sentences, line-length and size, and nothing else' {
        $files = Get-DocsFile @{ "$script:Guides/a.md" = Get-FrontMatterText @{ type = 'history' } $script:Record }
        Get-DocsFinding $files | ForEach-Object { $_.Rule } | Should-BeString 'links'
    }

    It 'are no exemption outside docs/' {
        $files = Get-DocsFile @{ 'src/NOTES.md' = "---`ntype: history`n---`n`n$($script:EmDash)`n" }
        Get-DocsFindingKey $files | Should-BeString 'src/NOTES.md:5: [dash]'
    }
}
