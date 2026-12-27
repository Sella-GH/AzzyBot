#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckCommon'
}

Describe 'New-StepResult' {
    It 'holds the status and the detail' {
        $result = New-StepResult 'FAIL' 'a detail'
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'a detail'
    }

    It 'refuses a status that is no result' {
        { New-StepResult 'MAYBE' } | Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError,*'
    }
}

Describe 'Invoke-Logged' {
    It 'returns the exit code and writes the command and its output to the log' {
        $log = New-LogFile
        $code = Invoke-Logged -Log $log -FilePath (Get-Process -Id $PID).Path -Arguments @(
            '-NoProfile', '-NonInteractive', '-Command', 'Write-Output hello; exit 3'
        )
        $code | Should-Be 3
        Get-Content -Raw $log | Should-MatchString 'hello'
        (Get-Content $log)[0] | Should-MatchString '^> '
    }

    It 'writes to a log in a folder whose name is a pattern' {
        $folder = New-Item -ItemType Directory -Force -Path (Join-Path $TestDrive 'log[1]')
        $log = Join-Path $folder.FullName 'step.log'
        $null = Invoke-Logged -Log $log -FilePath (Get-Process -Id $PID).Path -Arguments @(
            '-NoProfile', '-NonInteractive', '-Command', 'Write-Output hello'
        )
        $lines = @(Get-Content -LiteralPath $log)
        $lines[0] | Should-MatchString '^> '
        $lines | Should-ContainCollection 'hello'
    }

    It 'gives the command a variable and leaves one that was unset absent afterwards' {
        $log = New-LogFile
        $name = "LOCAL_CHECK_TEST_$([guid]::NewGuid().ToString('N'))"
        $null = Invoke-Logged -Log $log -FilePath (Get-Process -Id $PID).Path -Arguments @(
            '-NoProfile', '-NonInteractive', '-Command', "`"value=`$env:$name`""
        ) -Environment @{ $name = 'x' }
        Get-Content -Raw $log | Should-MatchString 'value=x'
        Test-Path -LiteralPath "Env:$name" | Should-BeFalse
    }

    It 'removes a variable with the value $null for the command and sets it again afterwards' {
        $log = New-LogFile
        $name = "LOCAL_CHECK_TEST_$([guid]::NewGuid().ToString('N'))"
        Set-Item -LiteralPath "Env:$name" -Value 'before'
        try
        {
            $null = Invoke-Logged -Log $log -FilePath (Get-Process -Id $PID).Path -Arguments @(
                '-NoProfile', '-NonInteractive', '-Command', "`"exists=`$(Test-Path Env:$name)`""
            ) -Environment @{ $name = $null }
            Get-Content -Raw $log | Should-MatchString 'exists=False'
            Get-Item -LiteralPath "Env:$name" | ForEach-Object Value | Should-BeString 'before'
        }
        finally
        {
            Remove-Item -LiteralPath "Env:$name" -ErrorAction Ignore
        }
    }
}
