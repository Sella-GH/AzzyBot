#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    # Each case is a script, and the numbers of the lines that the rule reports in it
    $text = 'a ' * 70
    $commands = ('true && ' * 16) + 'true'
    $script:EchoCases = @(
        @{ Case = 'the plain command'; Script = @('echo a'); Line = @(1) }
        @{ Case = 'a command substitution in a text'; Script = @('x="$(echo a)"'); Line = @(1) }
        @{ Case = 'a function'; Script = @('f() {', '  echo a', '}'); Line = @(2) }
        @{ Case = 'a subshell'; Script = @('( echo a )'); Line = @(1) }
        @{ Case = 'the command command'; Script = @('command echo a'); Line = @(1) }
        @{ Case = 'the builtin command'; Script = @('builtin echo a'); Line = @(1) }
        @{ Case = 'command with its option -p'; Script = @('command -p -- echo a'); Line = @(1) }
        @{ Case = 'a name with a backslash'; Script = @('\echo a'); Line = @(1) }
        @{ Case = 'a name in quotes'; Script = @('"echo" a'); Line = @(1) }
        @{ Case = 'an assignment in front'; Script = @('x=1 echo a'); Line = @(1) }
        @{ Case = 'a command substitution in a here-document'; Script = @('cat <<EOF', '$(echo a)', 'EOF'); Line = @(2) }
        @{ Case = 'an argument'; Script = @('printf ''%s'' echo'); Line = @() }
        @{ Case = 'the question what echo is'; Script = @('command -v echo'); Line = @() }
        @{ Case = 'a comment'; Script = @('# echo a'); Line = @() }
        @{ Case = 'a text in quotes'; Script = @('printf ''%s'' ''echo a'''); Line = @() }
        @{ Case = 'a here-document'; Script = @('cat <<''EOF''', 'echo a', 'EOF'); Line = @() }
        @{ Case = 'the text of a trap'; Script = @('trap ''echo a'' EXIT'); Line = @() }
        @{ Case = 'another name'; Script = @('echo_all a'); Line = @() }
        @{ Case = 'a program in a variable'; Script = @('"$tool" echo'); Line = @() }
    )

    $script:PassCases = @(
        @{ Case = 'a comment'; Script = @("# $text") }
        @{ Case = 'a trailing comment over column 121'; Script = @("true # $text") }
        @{ Case = 'a here-document'; Script = @('cat <<EOF', $text, 'EOF') }
        @{ Case = 'a here-document with a command substitution'; Script = @('cat <<-EOF', "`t`$(date) $text", "`tEOF") }
        @{ Case = 'a long text with a redirection behind it'; Script = @("printf '$text' >&2") }
        @{ Case = 'a long text with variables'; Script = @("die `"`${x} $text`"") }
        @{ Case = 'a long path'; Script = @("source /$('a' * 130)") }
        @{ Case = 'a long target of two redirections'; Script = @("cat < '$text' 2> /dev/null") }
        @{ Case = 'closing signs behind a test'; Script = @("if [[ -n `"$text`" ]]; then", '  true', 'fi') }
        @{ Case = 'closing signs behind a command substitution'; Script = @("x=`"`$(cmd '$text')`"") }
        @{ Case = 'closing braces and a semicolon'; Script = @("f() { die '$text'; }") }
        @{ Case = 'the end of a case'; Script = @('case $x in', "  '$text') ;;", 'esac') }
        @{ Case = 'the head of a loop'; Script = @("for x in '$text'; do", '  true', 'done') }
        @{ Case = 'an operator that ends the line: ||'; Script = @("grep '$text' ||", '  true') }
        @{ Case = 'an operator that ends the line: &&'; Script = @("grep '$text' &&", '  true') }
        @{ Case = 'an operator that ends the line: |'; Script = @("printf '$text' |", '  cat') }
        @{ Case = 'a line continuation'; Script = @("printf '$text' \", '  x') }
        @{ Case = 'the first line of a text over several lines'; Script = @("x=`"$text", 'b"') }
        @{ Case = 'a line in the middle of a text'; Script = @('x="a', $text, 'b"') }
        @{ Case = 'a middle line of a text with a command substitution'; Script = @('x="$(date)', $text, 'b"') }
        @{ Case = 'the last line of a text'; Script = @('x="a', "$text`" >&2") }
    )

    $script:FindCases = @(
        @{ Case = 'many commands'; Script = @($commands); Line = @(1) }
        @{ Case = 'a long text followed by another argument'; Script = @("printf '$text' x"); Line = @(1) }
        @{ Case = 'a long text followed by an empty one'; Script = @("printf '$text' `"`""); Line = @(1) }
        @{ Case = 'a long text followed by the argument then'; Script = @("printf '$text' then"); Line = @(1) }
        @{ Case = 'a long text followed by another command'; Script = @("die '$text'; exit 1"); Line = @(1) }
        @{ Case = 'a long text before an operator and a command'; Script = @("grep '$text' && true"); Line = @(1) }
        @{ Case = 'a long text followed by a comment'; Script = @("die '$text' # why"); Line = @(1) }
        @{ Case = 'a long pattern of a case'; Script = @('case $x in', "  '$text') true ;;", 'esac'); Line = @(2) }
        @{ Case = 'a command substitution in a long text'; Script = @("x=`"`$(date) $text`""); Line = @(1) }
        @{ Case = 'the last line of a text with a command behind it'; Script = @('printf "a', "$text`" x"); Line = @(2) }
        @{ Case = 'a long line of a command substitution'; Script = @('x="$(', $commands, ')"'); Line = @(2) }
        @{ Case = 'two long lines'; Script = @("printf '$text' x", 'true', "printf '$text' y"); Line = @(1, 3) }
    )
}

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckTools', 'ShellScriptRule'

    function script:Get-Finding
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string[]]$Line, [string]$Path = 'scripts/a.sh', [string]$NewLine = "`n")

        $content = ($Line -join $NewLine) + $NewLine

        return Find-ShellScriptFinding -Shfmt $script:Shfmt -Path $Path -ScriptText $content
    }

    # The numbers of the lines that one rule reports
    function script:Get-ReportedLine
    {
        [CmdletBinding()]
        [OutputType([int[]])]
        param([string]$Rule, [string[]]$Line, [string]$Path = 'scripts/a.sh', [string]$NewLine = "`n")

        return [int[]]@(Get-Finding -Line $Line -Path $Path -NewLine $NewLine | Where-Object Rule -CEQ $Rule |
                ForEach-Object { $_.Line })
    }
}

Describe 'Find-ShellScriptFinding' -Tag 'Network' {
    BeforeAll {
        $script:Shfmt = Install-PinnedTool -Name shfmt
    }

    It 'reports echo in <Case> on the lines <Line>' -ForEach $EchoCases {
        Get-ReportedLine -Rule 'avoid-echo' -Line $Script | Should-BeCollection $Line
    }

    It 'lets a long line pass for <Case>' -ForEach $PassCases {
        Get-ReportedLine -Rule 'short-line' -Line $Script | Should-BeCollection @()
    }

    It 'reports a long line for <Case>' -ForEach $FindCases {
        Get-ReportedLine -Rule 'short-line' -Line $Script | Should-BeCollection $Line
    }

    It 'takes <Length> characters for <Case>' -ForEach @(
        @{ Length = 120; Case = 'a line within the limit'; Line = @() }
        @{ Length = 121; Case = 'a line over the limit'; Line = @(1) }
    ) {
        # Two words, so that the line is no single long word
        $code = 'x ' + ('a' * ($Length - 4)) + ' b'
        $code.Length | Should-Be $Length
        Get-ReportedLine -Rule 'short-line' -Line $code | Should-BeCollection $Line
    }

    It 'counts characters and not bytes for the length of a line' {
        $code = "x='$([string]::new([char]0xE4, 100))' && true"
        Get-ReportedLine -Rule 'short-line' -Line $code | Should-BeCollection @()
    }

    It 'finds column 121 behind characters of several bytes' {
        # Character 121 lies in the second text, while byte 121 lies in the first one, which more code follows
        $code = "x='$([string]::new([char]0xE4, 60))'; y='$('a' * 70)'"
        Get-ReportedLine -Rule 'short-line' -Line $code | Should-BeCollection @()
    }

    It 'counts a character of two parts of UTF-16 once' {
        $code = "x='$([char]::ConvertFromUtf32(0x1F600) * 100)' && true"
        Get-ReportedLine -Rule 'short-line' -Line $code | Should-BeCollection @()
    }

    It 'leaves the carriage return of a line out' {
        $code = 'x ' + ('a' * 116) + ' b'
        Get-ReportedLine -Rule 'short-line' -Line $code -NewLine "`r`n" | Should-BeCollection @()
    }

    It 'sets no limit for the lines of the test <_>' -ForEach 'tests/linux.sh', 'src/a/tests/b.sh' {
        Get-ReportedLine -Rule 'short-line' -Line "printf '$('a ' * 70)' x" -Path $_ | Should-BeCollection @()
    }

    It 'holds <_> to the limit, which is no test' -ForEach 'scripts/a.sh', 'scripts/test-x.sh', 'contests/a.sh', 'Tests/a.sh' {
        Get-ReportedLine -Rule 'short-line' -Line "printf '$('a ' * 70)' x" -Path $_ | Should-BeCollection @(1)
    }

    It 'reports echo in a test too' {
        Get-ReportedLine -Rule 'avoid-echo' -Line 'echo a' -Path 'tests/a.sh' | Should-BeCollection @(1)
    }

    It 'gives each finding its line, rule and message, in the order of the lines' {
        $findings = @(Get-Finding -Line "printf '$('a ' * 70)' x", 'echo a')
        $findings.ForEach({ "$($_.Line) $($_.Rule)" }) | Should-BeCollection @('1 short-line', '2 avoid-echo')
        $findings[0].Message | Should-BeLikeString '*column 120*'
        $findings[1].Message | Should-BeLikeString 'Use printf with the format in single quotes*'
    }

    It 'reads a script with empty parts' {
        $lines = @(
            'x=', 'a=()', 'printf ''%s'' "" ''''', 'y="${x:-}${x/a/}"', 'for ((;;)); do break; done', 'cat <<EOF', 'EOF',
            '[[ -z "" ]] || true'
        )
        Get-Finding -Line $lines | Should-BeCollection @()
    }

    It 'finds nothing in an empty script' {
        Find-ShellScriptFinding -Shfmt $script:Shfmt -Path 'a.sh' -ScriptText '' | Should-BeCollection @()
    }

    It 'throws for a script that shfmt cannot read' {
        { Get-Finding -Line 'if true; then' } | Should-Throw -ExceptionMessage 'shfmt cannot read scripts/a.sh: *'
    }
}
