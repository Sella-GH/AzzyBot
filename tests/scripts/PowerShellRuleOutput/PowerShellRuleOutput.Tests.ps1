#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleOutput'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-AvoidOutNullFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a pipe into Out-Null'; Code = 'New-Item a | Out-Null' }
        @{ Case = 'a cast to void'; Code = '[void]$list.Add(1)' }
        @{ Case = 'the full name of the type'; Code = '[System.Void]$list.Add(1)' }
    ) {
        @(Find-Sample 'AvoidOutNull' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'an assignment to null'; Code = '$null = New-Item a' }
        @{ Case = 'the type of an output'; Code = 'function Get-A { [OutputType([void])] param() }' }
        @{ Case = 'the name in a text'; Code = 'Write-Output "a | Out-Null"' }
    ) {
        @(Find-Sample 'AvoidOutNull' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidConsoleOutputFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'the output stream'; Code = '[Console]::Out.WriteLine("a")' }
        @{ Case = 'WriteLine of the class'; Code = '[System.Console]::WriteLine("a")' }
        @{ Case = 'Write of the class'; Code = '[Console]::Write("a")' }
        @{ Case = 'the stream handed on'; Code = '$writer = [System.Console]::Out' }
    ) {
        @(Find-Sample 'AvoidConsoleOutput' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'the error stream'; Code = '[System.Console]::Error.WriteLine("a")' }
        @{ Case = 'the input'; Code = '$null = [Console]::In.ReadToEnd()' }
        @{ Case = 'an encoding'; Code = '[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)' }
        @{ Case = 'a flush'; Code = '[System.Console]::Out.Flush()' }
        @{ Case = 'another class'; Code = '[My.Console]::WriteLine("a")' }
    ) {
        @(Find-Sample 'AvoidConsoleOutput' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidCommaReturnFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a return with a comma in front'; Code = 'function Get-A { return , $rows }' }
        @{ Case = 'a comma in front of a list'; Code = 'function Get-A { return ,@(1, 2) }' }
        @{ Case = 'a comma in front without return'; Code = 'function Get-A { , $rows }' }
        @{ Case = 'Write-Output with -NoEnumerate'; Code = 'Write-Output -NoEnumerate $rows' }
        @{ Case = 'WriteObject that does not enumerate'; Code = 'function Get-A { [CmdletBinding()] param() $PSCmdlet.WriteObject($rows, $false) }' }
    ) {
        @(Find-Sample 'AvoidCommaReturn' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a return of the list'; Code = 'function Get-A { return $rows }' }
        @{ Case = 'a return of two values'; Code = 'function Get-A { return $a, $b }' }
        @{ Case = 'a list of one that goes into an expression'; Code = 'function Get-A { $a = , $b; Set-B -Value (, $a); @(, $a) }' }
        @{ Case = 'a list of one that a command takes'; Code = 'function Get-A { , $rows | Set-B }' }
        @{ Case = 'WriteObject that enumerates'; Code = 'function Get-A { [CmdletBinding()] param() $PSCmdlet.WriteObject($rows, $true) }' }
        @{ Case = 'ConvertFrom-Json with -NoEnumerate'; Code = '$a = ConvertFrom-Json -NoEnumerate $text' }
    ) {
        @(Find-Sample 'AvoidCommaReturn' $Code) | Should-BeCollection -Count 0
    }
}
