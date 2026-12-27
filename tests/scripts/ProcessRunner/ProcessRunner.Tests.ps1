#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'ProcessRunner'
    $script:Pwsh = (Get-Process -Id $PID).Path
}

Describe 'Invoke-Process' {
    It 'returns the exit code, the output and the error' {
        $result = Invoke-Process -FilePath $script:Pwsh -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', '[Console]::Out.Write("out"); [Console]::Error.Write("err"); exit 3')
        $result.ExitCode | Should-Be 3
        $result.Output | Should-BeString 'out'
        $result.Error | Should-BeString 'err'
    }

    It 'returns the non-empty lines of the output, then of the error' {
        $result = Invoke-Process -FilePath $script:Pwsh -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', '[Console]::Out.Write("a`n`nb`n"); [Console]::Error.Write("c`n")')
        $result.Lines | Should-BeCollection @('a', 'b', 'c')
    }

    It 'passes an argument with a space and a quote unchanged' {
        $script = Join-Path $TestDrive 'echo.ps1'
        Set-Content -Path $script -Value '[Console]::Out.Write($args[0])'
        $result = Invoke-Process -FilePath $script:Pwsh -ArgumentList @(
            '-NoProfile', '-NonInteractive', '-File', $script, 'a "b" c'
        )
        $result.Output | Should-BeString 'a "b" c'
    }

    It 'decodes the output as UTF-8' {
        $result = Invoke-Process -FilePath $script:Pwsh -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', '[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); [Console]::Out.Write([string][char]0xE4)')
        $result.Output | Should-BeString ([string][char]0xE4)
    }

    # The child writes a file into its working directory instead of printing its path, because on macOS the temporary folder is behind a symbolic link (/var to /private/var) that the child resolves
    It 'runs in the working directory' {
        $directory = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'work')).FullName
        $null = Invoke-Process -FilePath $script:Pwsh -ArgumentList @(
            '-NoProfile', '-NonInteractive', '-Command', "Set-Content -Path 'marker.txt' -Value 'here'"
        ) -WorkingDirectory $directory
        Test-Path -LiteralPath (Join-Path $directory 'marker.txt') | Should-BeTrue
    }

    It 'runs in the current location when no directory is given' {
        $directory = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'current')).FullName
        Push-Location $directory
        try
        {
            $null = Invoke-Process -FilePath $script:Pwsh -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', "Set-Content -Path 'marker.txt' -Value 'here'")
        }
        finally
        {
            Pop-Location
        }
        Test-Path -LiteralPath (Join-Path $directory 'marker.txt') | Should-BeTrue
    }

    It 'reads a relative working directory from the current location' {
        $directory = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'outer/inner')).FullName
        Push-Location (Join-Path $TestDrive 'outer')
        try
        {
            $null = Invoke-Process -FilePath $script:Pwsh -ArgumentList @(
                '-NoProfile', '-NonInteractive', '-Command', "Set-Content -Path 'marker.txt' -Value 'here'"
            ) -WorkingDirectory 'inner'
        }
        finally
        {
            Pop-Location
        }
        Test-Path -LiteralPath (Join-Path $directory 'marker.txt') | Should-BeTrue
    }

    It 'kills a program with all that it started after its time limit, and keeps what it wrote' {
        $marker = Join-Path $TestDrive 'started.txt'
        $command = "[Console]::Out.WriteLine('before'); `$p = Start-Process -FilePath '$script:Pwsh' -ArgumentList '-NoProfile', '-Command', 'Start-Sleep 120' -PassThru; Set-Content -LiteralPath '$marker' -Value `$p.Id; Start-Sleep 120"
        $result = Invoke-Process -FilePath $script:Pwsh -ArgumentList @(
            '-NoProfile', '-NonInteractive', '-Command', $command
        ) -TimeoutSeconds 20
        $result.TimedOut | Should-BeTrue
        $result.Lines | Should-ContainCollection 'before'
        $id = [int](Get-Content -LiteralPath $marker)
        # The system may need a moment to remove a killed process
        $left = Get-Process -Id $id -ErrorAction Ignore
        if ($left) { $null = $left.WaitForExit(5000) }
        Get-Process -Id $id -ErrorAction Ignore | Should-BeCollection @()
    }

    It 'gives a program with a console of its own no input, and says that it did not run out of time' {
        $result = Invoke-Process -FilePath $script:Pwsh -ArgumentList @(
            '-NoProfile', '-NonInteractive', '-Command', 'if ([Console]::In.ReadToEnd()) { exit 4 }; exit 3'
        ) -TimeoutSeconds 600 -OwnConsole
        $result.TimedOut | Should-BeFalse
        $result.ExitCode | Should-Be 3
    }

    It 'writes the input as UTF-8 without a byte order mark and closes it: <Name>' -ForEach @(
        @{ Name = 'a text beyond ASCII'; Text = [string][char]0xE4; Expected = 'C3A4' }
        @{ Name = 'an empty text'; Text = ''; Expected = '' }
    ) {
        $command = '$read = [System.IO.MemoryStream]::new(); [Console]::OpenStandardInput().CopyTo($read); [Console]::Out.Write([Convert]::ToHexString($read.ToArray()))'
        $result = Invoke-Process -FilePath $script:Pwsh -ArgumentList @(
            '-NoProfile', '-NonInteractive', '-Command', $command
        ) -InputText $Text
        $result.Output | Should-BeString $Expected -CaseSensitive
    }

    It 'returns the result of a program that ends without reading a long input' {
        $result = Invoke-Process -FilePath $script:Pwsh -ArgumentList @(
            '-NoProfile', '-NonInteractive', '-Command', 'exit 5'
        ) -InputText ('x' * 4MB)
        $result.ExitCode | Should-Be 5
    }

    It 'throws for a program that does not exist' {
        { Invoke-Process -FilePath (Join-Path $TestDrive 'no-such-program') } |
            Should-Throw -ExceptionMessage '*no-such-program*' -FullyQualifiedErrorId 'Win32Exception,*'
    }
}
