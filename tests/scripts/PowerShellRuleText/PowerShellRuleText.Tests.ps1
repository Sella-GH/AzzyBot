#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleText'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-AvoidTypographicQuoteFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'an apostrophe in a text'; Code = "Write-Output `"It$([char]0x2019)s`"" }
        @{ Case = 'a quotation mark that ends a text'; Code = "Write-Output 'a$([char]0x2019)" }
        @{ Case = 'a mark in a comment'; Code = "# $([char]0x201C)a$([char]0x201D)" }
    ) {
        @(Find-Sample 'AvoidTypographicQuote' $Code) | Should-BeCollection -Count 1
    }

    It 'names the line and the column of the first mark of each line' {
        $found = @(Find-Sample 'AvoidTypographicQuote' @('# a', "# b $([char]0x201E)c$([char]0x2018)", "# $([char]0x201A)"))
        $found.Extent.StartLineNumber | Should-BeCollection @(2, 3)
        $found.Extent.StartColumnNumber | Should-BeCollection @(5, 3)
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'straight marks'; Code = 'Write-Output "it''s"' }
        @{ Case = 'the character by its number'; Code = '$a = [char]0x2019' }
        @{ Case = 'other characters beyond ASCII'; Code = "Write-Output '$([char]0x00AB)a$([char]0x2026)'" }
    ) {
        @(Find-Sample 'AvoidTypographicQuote' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidLineContinuationFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a backtick in front of a parameter'; Code = 'Get-Item -Path a `', '    -Force' }
        @{ Case = 'a backtick in front of a pipe'; Code = 'Get-Item a `', '    | Sort-Object' }
    ) {
        @(Find-Sample 'AvoidLineContinuation' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a break after a pipe or an open bracket'; Code = 'Get-Item a |', '    Sort-Object @(', '        "Name")' }
        @{ Case = 'a backtick in a comment'; Code = '# a `', '$a = 1' }
        @{ Case = 'an escape inside a line'; Code = '$a = "a`n"' }
    ) {
        @(Find-Sample 'AvoidLineContinuation' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseStrictPatternFinding' {
    It 'reports the pattern <Pattern>' -ForEach @(
        @{ Pattern = '^a$' }
        @{ Pattern = '\d+' }
        @{ Pattern = '^\w+\z' }
        @{ Pattern = 'a\\$' }
    ) {
        @(Find-Sample 'UseStrictPattern' "param([ValidatePattern('$Pattern')][string]`$Name)") |
            Should-BeCollection -Count 1
    }

    It 'allows the pattern <Pattern>' -ForEach @(
        @{ Pattern = '^[0-9]+\z' }
        @{ Pattern = '^\$' }
        @{ Pattern = 'a\\d' }
        @{ Pattern = '\D\s' }
    ) {
        @(Find-Sample 'UseStrictPattern' "param([ValidatePattern('$Pattern')][string]`$Name)") |
            Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidTextMethodFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'StartsWith'; Code = '$a.StartsWith("b")' }
        @{ Case = 'EndsWith with a comparison'; Code = '$a.EndsWith($b, [System.StringComparison]::Ordinal)' }
        @{ Case = 'a method in other capital letters'; Code = '$a.Trim().startswith("b")' }
    ) {
        $found = @(Find-Sample 'AvoidTextMethod' $Code)
        $found | Should-BeCollection -Count 1 -ErrorAction Stop
        $found[0].Message | Should-MatchString '-cmatch ''\^abc'' or -cmatch ''abc\\z'''
        $found[0].Message | Should-MatchString '\[regex\]::Escape\(\)'
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'the operator'; Code = '$a -cmatch "^$([regex]::Escape($b))"' }
        @{ Case = 'another method'; Code = '$a.IndexOf("b", [System.StringComparison]::Ordinal)' }
        @{ Case = 'the name in a text or a comment'; Code = '"a.StartsWith(1)" # $a.EndsWith(1)' }
    ) {
        @(Find-Sample 'AvoidTextMethod' $Code) | Should-BeCollection -Count 0
    }

    It 'reads no test' {
        @(Find-Sample 'AvoidTextMethod' '$a.StartsWith("b")' 'tests/A.Tests.ps1') | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseShortLineFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'code that ends in column 121'; Code = "`$$('a' * 116) = 1" }
        @{ Case = 'code behind a long text'; Code = "`$a = '$('b' * 120)' -f `$c" }
        @{ Case = 'two texts behind the column'; Code = "Get-Item '$('b' * 110)', 'c', 'd'" }
        @{ Case = 'code behind the end of a text over several lines'; Code = "`$a = @'", 'b', "'@ -replace '$('c' * 110)', 'd'" }
        @{ Case = 'a brace that opens and closes behind the column'; Code = "It '$('b' * 120)' { }" }
        @{ Case = 'a pipe with a command behind it'; Code = "'$('b' * 120)' | Get-A" }
        @{ Case = 'code in front of a comment'; Code = "`$$('a' * 120) = 1 # b" }
    ) {
        @(Find-Sample 'UseShortLine' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'code that ends in column 120'; Code = "`$$('a' * 115) = 1" }
        @{ Case = 'a long comment'; Code = "`$a = 1 # $('b' * 200)" }
        @{ Case = 'a long help text'; Code = '<#', ('b' * 200), '#>' }
        @{ Case = 'one text with closing brackets behind it'; Code = "`$a = @(@{ B = `"$('b ' * 90)`$c`" })" }
        @{ Case = 'one text with an opening brace at the end of the line'; Code = "It '$('b' * 120)' {", '}' }
        @{ Case = 'one text with a pipe at the end of the line'; Code = "Get-A '$('b' * 120)' |", '    Get-B' }
        @{ Case = 'a long line inside a text over several lines'; Code = "`$a = @'", ('b ' * 90), "'@" }
    ) {
        @(Find-Sample 'UseShortLine' $Code) | Should-BeCollection -Count 0
    }

    It 'names the first code behind the column, once for each line' {
        $found = @(Find-Sample 'UseShortLine' @('$a = 1', "`$b = `$$('c' * 116) + `$d + `$e"))
        $found | Should-BeCollection -Count 1 -ErrorAction Stop
        $found[0].Extent.StartLineNumber | Should-Be 2
        $found[0].Extent.Text | Should-BeLikeString '$c*'
    }

    It 'reports nothing in <_>, a file of the tests' -ForEach @(
        'tests/A.Tests.ps1'
        'scripts/A.Tests.ps1'
        'tests/Helpers.ps1'
        'tests/Helpers.psm1'
    ) {
        @(Find-Sample 'UseShortLine' "`$$('a' * 200) = 1" $_) | Should-BeCollection -Count 0
    }

    It 'reports a long line in <_>' -ForEach 'scripts/Test-A.ps1', 'scripts/A.psm1', 'scripts/A.psd1' {
        @(Find-Sample 'UseShortLine' "`$$('a' * 200) = 1" $_) | Should-BeCollection -Count 1
    }
}
