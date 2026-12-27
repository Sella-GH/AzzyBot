#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleProgram'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-UseNonInteractiveFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a script without -NonInteractive'; Code = 'pwsh -NoProfile -File a.ps1' }
        @{ Case = 'a text without -NoProfile'; Code = 'pwsh.exe -NonInteractive -Command "1"' }
        @{ Case = 'the running PowerShell'; Code = '& ([System.Environment]::ProcessPath) -NoProfile -File $script @rest' }
        @{ Case = 'a path to pwsh'; Code = '& "C:\tools\pwsh.exe" -File a.ps1' }
        @{ Case = 'a list of arguments'; Code = '$a = @("-NoProfile", "-File", $script)' }
        @{ Case = 'a list without brackets'; Code = '$a = "-NoProfile", "-File"' }
        @{ Case = 'a list of one argument'; Code = '$a = @("-NoProfile")' }
        @{ Case = 'a list on several lines'; Code = '$a = @(', '"-NoProfile"', '"-File"', ')' }
    ) {
        @(Find-Sample 'UseNonInteractive' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'both switches'; Code = 'pwsh -NoProfile -NonInteractive -File a.ps1' }
        @{ Case = 'both switches shortened'; Code = '& pwsh.exe -nop -noni -c "1"' }
        @{ Case = 'a value in front'; Code = 'pwsh -NoProfile -NonInteractive -WorkingDirectory $folder -File a.ps1' }
        @{ Case = 'switches that can stand in a splatted list'; Code = 'pwsh @flags -File a.ps1' }
        @{ Case = 'a start without a script or a text'; Code = 'pwsh -Version' }
        @{ Case = 'a list with both'; Code = '$a = @("-NoProfile", "-NonInteractive", "-File")' }
        @{ Case = 'a list of another program'; Code = '$a = @("-File", "a")' }
        @{ Case = 'another program'; Code = 'git -c a=b status' }
    ) {
        @(Find-Sample 'UseNonInteractive' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseNativeErrorActionFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a program in a script'; Name = 'scripts/a.ps1'; Code = 'git status' }
        @{ Case = 'a program in a module'; Name = 'scripts/a.psm1'; Code = 'function Get-A { gh pr list }' }
        @{ Case = 'the running PowerShell'; Name = 'scripts/a.ps1'; Code = '& ([System.Environment]::ProcessPath) -File a.ps1' }
        @{
            Case = 'a preference that is switched off'
            Name = 'scripts/a.ps1'
            Code = '$PSNativeCommandUseErrorActionPreference = $false', 'git status'
        }
        @{ Case = 'a preference that only a function sets'; Name = 'scripts/a.ps1'; Code = 'function Get-A { $PSNativeCommandUseErrorActionPreference = $true; git status }' }
        @{ Case = 'an exit code that a function reads'; Name = 'scripts/a.ps1'; Code = 'function Get-A { & $tool; return $LASTEXITCODE }' }
    ) {
        @(Find-Sample 'UseNativeErrorAction' $Code $Name) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{
            Case = 'the preference at the top'
            Name = 'scripts/a.ps1'
            Code = '$PSNativeCommandUseErrorActionPreference = $true', 'git status'
        }
        @{ Case = 'commands, functions of the file and aliases'; Name = 'scripts/a.ps1'; Code = 'function helper { }', 'Get-Item a; helper; 1 | foreach { $_ }; mkdir b; .\build.ps1; . ./a.ps1' }
        @{ Case = 'a program that a variable names'; Name = 'scripts/a.ps1'; Code = '& $tool status' }
        @{ Case = 'a test'; Name = 'tests/a.Tests.ps1'; Code = 'git status; function Get-A { $LASTEXITCODE }' }
        @{ Case = 'a file that others load'; Name = 'tests/Helpers.ps1'; Code = 'git status' }
        @{ Case = 'a function that switches the stop off'; Name = 'scripts/a.ps1'; Code = 'function Get-A { $PSNativeCommandUseErrorActionPreference = $false; & $tool; $LASTEXITCODE }' }
        @{ Case = 'an exit code that is read outside a function'; Name = 'scripts/a.ps1'; Code = '& $tool', 'exit $LASTEXITCODE' }
        @{ Case = 'an exit code that is only set'; Name = 'scripts/a.ps1'; Code = 'function Get-A { $global:LASTEXITCODE = 0 }' }
    ) {
        @(Find-Sample 'UseNativeErrorAction' $Code $Name) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseIntegerExitCodeFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a text'; Code = 'exit "1"' }
        @{ Case = 'the result of a command'; Code = 'exit (Get-Code)' }
        @{ Case = 'a property'; Code = 'exit $result.ExitCode' }
        @{ Case = 'a truth value'; Code = 'exit ($count -gt 0)' }
        @{ Case = 'a variable without a type'; Code = '$code = 1', 'exit $code' }
    ) {
        @(Find-Sample 'UseIntegerExitCode' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'exit alone'; Code = 'exit' }
        @{ Case = 'a number'; Code = 'exit 2' }
        @{ Case = 'a negative number'; Code = 'exit -1' }
        @{ Case = 'a number in brackets'; Code = 'exit (1)' }
        @{ Case = 'the exit code of a program'; Code = 'exit $LASTEXITCODE' }
        @{ Case = 'a typed variable'; Code = '[int]$code = $result.ExitCode', 'exit $code' }
        @{ Case = 'a typed parameter'; Code = 'function Stop-A { param([int]$ExitCode) exit $ExitCode }' }
        @{ Case = 'a cast'; Code = 'exit [int]$result.ExitCode' }
    ) {
        @(Find-Sample 'UseIntegerExitCode' $Code) | Should-BeCollection -Count 0
    }
}
