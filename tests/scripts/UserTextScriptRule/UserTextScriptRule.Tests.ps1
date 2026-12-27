#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'ConventionFinding', 'UserTextScriptRule'

    function script:Get-Line
    {
        [CmdletBinding()]
        [OutputType([int])]
        param([string]$Path, [string[]]$Line)

        return Find-ScriptUserTextFinding -Lines $Line -RelativePath $Path | ForEach-Object { $_.Line }
    }
}

Describe 'user-text-semicolon in PowerShell messages' {
    It 'reports <Name>' -ForEach @(
        @{ Name = 'a new exception'; Line = @('throw [System.NotSupportedException]::new("One; two.")'); Expected = @(1) }
        @{
            Name = 'a later argument of a new exception'
            Line = @('throw [System.ArgumentException]::new(''name'', "One; two.")')
            Expected = @(1)
        }
        @{
            Name = 'a later line of a new exception'
            Line = @('throw [System.ArgumentException]::new(', '    ''name'',', '    ''One; two.'')')
            Expected = @(3)
        }
        @{
            Name = 'a formatted message of a new exception'
            Line = @('throw [System.FormatException]::new((''One; {0}.'' -f $a))')
            Expected = @(1)
        }
        @{
            Name = 'a nested exception, once'
            Line = @('throw [System.IO.IOException]::new(''One.'', [System.FormatException]::new(''Two; three.''))')
            Expected = @(1)
        }
        @{ Name = 'a throw of a string'; Line = @('', 'throw "One; two."'); Expected = @(2) }
        @{ Name = 'a single-quoted throw'; Line = @("throw 'One; two.'"); Expected = @(1) }
        @{ Name = 'a throw of a format'; Line = @('throw "Cannot read {0}; try again." -f $path'); Expected = @(1) }
        @{ Name = 'a later line of joined strings'; Line = @("throw 'One, ' +", "    'two; three.'"); Expected = @(2) }
        @{ Name = 'a format in parentheses'; Line = @('Write-Error ("{0}; two." -f $a)'); Expected = @(1) }
        @{ Name = 'a format of the console'; Line = @("[Console]::WriteLine('One; {0}' -f `$x)"); Expected = @(1) }
        @{ Name = 'Write-Error'; Line = @('Write-Error "One; two."'); Expected = @(1) }
        @{ Name = 'Write-Warning with a parameter'; Line = @('Write-Warning -Message "One; two."'); Expected = @(1) }
        @{ Name = 'Write-Host'; Line = @("Write-Host 'One; two.'"); Expected = @(1) }
        @{ Name = 'Write-Output'; Line = @('Write-Output "One; two."'); Expected = @(1) }
        @{ Name = 'a line of the console'; Line = @("[Console]::WriteLine('One; two.')"); Expected = @(1) }
        @{
            Name = 'a line of the error stream'
            Line = @('[System.Console]::Error.WriteLine("One; two.")')
            Expected = @(1)
        }
        @{ Name = 'a text of the output stream'; Line = @("[Console]::Out.Write('One; two.')"); Expected = @(1) }
        @{ Name = 'a step result'; Line = @('New-StepResult ''FAIL'' "One; two."'); Expected = @(1) }
        @{ Name = 'an AppendLine'; Line = @("`$null = `$b.AppendLine('One; two.')"); Expected = @(1) }
        @{
            Name = 'a semicolon on a later line of a here-string'
            Line = @('throw @"', 'One', 'two; three', '"@')
            Expected = @(3)
        }
    ) {
        Get-Line 'scripts/A.ps1' $Line | Should-BeCollection $Expected
    }

    It 'leaves <Name> alone' -ForEach @(
        @{ Name = 'a message without one'; Line = @('throw [System.NotSupportedException]::new("One. Two.")') }
        @{ Name = 'a semicolon in a subexpression'; Line = @('throw "One $(Get-A; Get-B) two."') }
        @{ Name = 'a string in a subexpression of a new exception'; Line = @('throw [System.FormatException]::new("One $($a -join '';'') two.")') }
        @{ Name = 'a later argument of the console'; Line = @('[Console]::WriteLine(''{0}'', ''a;b'')') }
        @{ Name = 'a value of a format'; Line = @("throw 'One {0}.' -f 'a;b'") }
        @{ Name = 'a string that is split'; Line = @("Write-Output ('a;b' -split ';')") }
        @{ Name = 'a regular expression'; Line = @("`$r = [regex]::new('a;b')") }
        @{ Name = 'a string that is no message'; Line = @("`$text = 'One; two.'") }
        @{ Name = 'a comment'; Line = @('# throw "One; two."') }
        @{ Name = 'a message inside a string'; Line = @("`$source = 'throw ""One; two.""'") }
        @{ Name = 'a throw of a variable'; Line = @('throw $message') }
        @{ Name = 'a writer that is not the console'; Line = @("`$writer.WriteLine('a;b')") }
    ) {
        Get-Line 'scripts/A.psm1' $Line | Should-BeCollection @()
    }
}

Describe 'user-text-semicolon in the messages of a hook' {
    It 'reports the printf of a hook, in the format and in a value' {
        Get-Line '.githooks/pre-commit' @(
            "    printf 'pre-commit: one; two.\n' >&2", "    printf 'pre-commit: one. Two.\n' >&2"
            "printf '%s\n' ""one; two""", "# printf 'a; b'", "printf 'one %s\n' ""`${x}""; exit 1"
            "git diff --quiet || printf 'one; two\n'", "printf -v text 'one; two'"
        ) | Should-BeCollection @(1, 3, 6, 7)
    }

    It 'reports the echo of a hook' {
        Get-Line '.githooks/pre-commit' @(
            '    echo "pre-commit: one; two." >&2', '    echo "pre-commit: one. Two." >&2', '# echo "a; b"'
        ) | Should-BeCollection @(1)
    }

    It 'reports an echo that is not at the start of its line' {
        Get-Line '.githooks/pre-commit' @(
            'git diff --quiet || echo "one; two"', '{ echo "one; two" >&2; exit 1; }', '>&2 echo "one; two"',
            'main) echo "one; two" ;;'
        ) | Should-BeCollection @(1, 2, 3, 4)
        Get-Line '.githooks/pre-commit' @('test -f a && echo "yes" || echo "no; stop"', 'echo "a." >&2; echo "b."') |
            Should-BeCollection @(1)
    }

    It 'leaves the code of a shell expansion alone' {
        Get-Line '.githooks/pre-commit' @('    echo "pre-commit: $(a; b) and ${c} failed." >&2') |
            Should-BeCollection @()
    }

    It 'reads no other file' {
        Get-Line 'docs/A.md' @('throw "One; two."') | Should-BeCollection @()
    }
}

Describe 'Get-ScriptMessage' {
    It 'returns the messages of a script with their lines and without the code of a string' {
        $message = @(
            Get-ScriptMessage -RelativePath 'a.ps1' -Lines '$a = ''other''', 'Write-Host "One $($a.Length) two."', 'throw ''Three.'''
        )

        $message.Line | Should-BeCollection @(2, 3)
        $message[0].Text | Should-NotMatchString 'Length'
        $message[0].Text | Should-MatchString 'One .* two'
    }

    It 'returns the echoes of a hook and nothing of another file' {
        (Get-ScriptMessage -RelativePath '.githooks/pre-commit' -Lines 'echo "One ${x} two"').Text | Should-BeString '"One  two"'
        @(Get-ScriptMessage -RelativePath 'a.py' -Lines 'print("x")').Count | Should-Be 0
    }
}
