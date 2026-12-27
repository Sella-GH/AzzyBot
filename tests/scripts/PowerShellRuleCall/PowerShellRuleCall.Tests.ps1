#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleCall'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-UseWebTimeoutFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a call without a time limit'; Code = 'Invoke-RestMethod -Uri $uri' }
        @{ Case = 'a call with only the limit of the connection'; Code = 'Invoke-WebRequest -Uri $uri -ConnectionTimeoutSeconds 10' }
        @{ Case = 'a call with only the limit of the operation'; Code = 'Invoke-WebRequest -Uri $uri -OperationTimeoutSeconds 10' }
        @{ Case = 'a splatted table that lacks a limit'; Code = 'function Get-A { $p = @{ Uri = $uri; ConnectionTimeoutSeconds = 10 }; Invoke-RestMethod @p }' }
    ) {
        @(Find-Sample 'UseWebTimeout' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'both limits'; Code = 'Invoke-RestMethod -Uri $uri -ConnectionTimeoutSeconds 10 -OperationTimeoutSeconds 30' }
        @{ Case = 'the alias of the limit of the connection'; Code = 'Invoke-WebRequest -Uri $uri -TimeoutSec 10 -OperationTimeoutSeconds 30' }
        @{ Case = 'a splatted table with both'; Code = 'function Get-A { $p = @{ ConnectionTimeoutSeconds = 10; OperationTimeoutSeconds = 30 }; Invoke-RestMethod @p }' }
        @{ Case = 'a limit added to a splatted table'; Code = 'function Get-A { $p = @{ TimeoutSec = 10 }; $p["OperationTimeoutSeconds"] = 30; Invoke-RestMethod @p }' }
        @{ Case = 'a table that is a parameter'; Code = 'function Get-A([hashtable]$p) { Invoke-RestMethod @p }' }
        @{ Case = 'a table that a function returns'; Code = 'function Get-A { $p = Get-Argument; Invoke-RestMethod @p }' }
        @{ Case = 'a table of another function, which is hidden'; Code = 'function Get-A { Invoke-RestMethod @p }', 'function Get-B { $p = @{ Uri = 1 } }' }
        @{ Case = 'another command'; Code = 'Get-Content -Path $uri' }
    ) {
        @(Find-Sample 'UseWebTimeout' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidSkipCertificateCheckFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'the parameter'; Code = 'Invoke-RestMethod -Uri $uri -SkipCertificateCheck' }
        @{ Case = 'the parameter on a command of our own'; Code = 'Get-Thing -SkipCertificateCheck:$insecure' }
        @{ Case = 'the key of a hashtable'; Code = '$p = @{ SkipCertificateCheck = $true }' }
    ) {
        @(Find-Sample 'AvoidSkipCertificateCheck' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'the check switched on'; Code = 'Invoke-RestMethod -Uri $uri -SkipCertificateCheck:$false' }
        @{ Case = 'another switch that skips'; Code = 'Invoke-RestMethod -Uri $uri -SkipHttpErrorCheck' }
        @{ Case = 'the name in a text'; Code = 'Write-Output "no -SkipCertificateCheck"' }
    ) {
        @(Find-Sample 'AvoidSkipCertificateCheck' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseJsonDepthFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a call without a depth'; Code = '$a | ConvertTo-Json' }
        @{ Case = 'a splatted table without a depth'; Code = '$p = @{ Compress = $true }', '$a | ConvertTo-Json @p' }
        @{ Case = 'the parameter of debugging'; Code = 'ConvertTo-Json -InputObject $a -Debug' }
        @{
            Case = 'a splatted key that only fits the name when its dot stands for any character'
            Code = '$p = @{ ''Dep.'' = 5 }', '$a | ConvertTo-Json @p'
        }
    ) {
        @(Find-Sample 'UseJsonDepth' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a depth'; Code = '$a | ConvertTo-Json -Depth 5 -Compress' }
        @{ Case = 'a splatted table with a depth'; Code = '$p = [ordered]@{ Depth = 5 }', '$a | ConvertTo-Json @p' }
        @{ Case = 'a shortened key in other capital letters'; Code = '$p = @{ dep = 5 }', '$a | ConvertTo-Json @p' }
        @{ Case = 'the reading of JSON'; Code = '$a | ConvertFrom-Json' }
    ) {
        @(Find-Sample 'UseJsonDepth' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidReadHostFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a question'; Code = '$name = Read-Host -Prompt "Name"' }
        @{ Case = 'the name with its module'; Code = 'Microsoft.PowerShell.Utility\Read-Host' }
    ) {
        @(Find-Sample 'AvoidReadHost' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a mock of it'; Code = 'Mock Read-Host { "a" }' }
        @{ Case = 'Write-Host'; Code = 'Write-Host "a"' }
    ) {
        @(Find-Sample 'AvoidReadHost' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidEnvironmentMethodFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'two arguments'; Code = '[System.Environment]::SetEnvironmentVariable($name, $value)' }
        @{ Case = 'the short type'; Code = '[Environment]::SetEnvironmentVariable("A", $null)' }
        @{ Case = 'the target Process as a text'; Code = '[Environment]::SetEnvironmentVariable("A", "b", "Process")' }
        @{ Case = 'the target Process as a value'; Code = '[Environment]::SetEnvironmentVariable("A", "b", [System.EnvironmentVariableTarget]::Process)' }
    ) {
        @(Find-Sample 'AvoidEnvironmentMethod' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'the target User'; Code = '[Environment]::SetEnvironmentVariable("A", "b", "User")' }
        @{ Case = 'the target Machine'; Code = '[Environment]::SetEnvironmentVariable("A", "b", [System.EnvironmentVariableTarget]::Machine)' }
        @{ Case = 'a target that only the run knows'; Code = '[Environment]::SetEnvironmentVariable("A", "b", $target)' }
        @{ Case = 'the reading of a variable'; Code = '[Environment]::GetEnvironmentVariable("A")' }
    ) {
        @(Find-Sample 'AvoidEnvironmentMethod' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseLiteralPathFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a variable through -Path'; Code = 'Get-Content -Path $file' }
        @{ Case = 'a variable by position'; Code = 'Test-Path $file' }
        @{ Case = 'an expression'; Code = 'Get-Item (Join-Path $root "a")' }
        @{ Case = 'a text with a variable'; Code = 'Remove-Item "$root/a" -Recurse -Force' }
        @{ Case = 'a member behind a switch'; Code = 'Get-Content -Raw $file.FullName' }
        @{ Case = 'a value behind another parameter and its value'; Code = 'Get-Content -Encoding utf8NoBOM $file' }
        @{ Case = 'a value of -Path behind a colon'; Code = 'Get-Item -Path:$file' }
        @{ Case = 'the first path of Copy-Item'; Code = 'Copy-Item $source "b"' }
        @{ Case = 'a list that holds a variable'; Code = 'Remove-Item $file, "b"' }
        @{ Case = 'the path behind the pattern of Select-String'; Code = 'Select-String "a" $file' }
        @{ Case = 'the path of Select-String beside its pattern by name'; Code = 'Select-String -Pattern "a" $file' }
        @{ Case = 'the path of a file to write'; Code = '$a | Out-File -FilePath $log' }
        @{ Case = 'the name of Get-ChildItem, which is a switch'; Code = 'Get-ChildItem -Name $folder' }
        @{ Case = 'Split-Path that looks for the file'; Code = 'Split-Path -Leaf -Resolve $file' }
        @{ Case = 'the name with its module'; Code = 'Microsoft.PowerShell.Management\Get-Item $file' }
    ) {
        @(Find-Sample 'UseLiteralPath' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = '-LiteralPath'; Code = 'Get-Content -LiteralPath $file' }
        @{ Case = 'a value beside -LiteralPath'; Code = 'Set-Content -LiteralPath $file $text' }
        @{ Case = 'a value beside the short name of -LiteralPath'; Code = 'Set-Content -LP $file $text' }
        @{ Case = 'a text of the script'; Code = 'Get-Content -Path "README.md"' }
        @{ Case = 'a list of texts'; Code = 'Remove-Item "a", "b"' }
        @{ Case = 'a pattern that the script writes'; Code = 'Get-ChildItem -Path (Join-Path $root "*.ps1")' }
        @{ Case = 'a pattern in a text with a variable'; Code = 'Remove-Item "$root/?.log"' }
        @{ Case = 'Split-Path, which only reads the text'; Code = 'Split-Path -Parent $PSScriptRoot' }
        @{ Case = 'the pattern of Select-String'; Code = '$text | Select-String $pattern' }
        @{ Case = 'values of other parameters'; Code = 'Get-ChildItem -LiteralPath $root -Filter $filter', 'Set-Content -Value $text -Path "a"' }
        @{
            Case = 'commands without -LiteralPath'
            Code = 'New-Item -Path $folder -ItemType Directory', 'Join-Path $root "a"', 'Get-Thing -Path $file'
        }
        @{ Case = 'a position that means something else'; Code = 'Add-Type $definition', 'Test-Json $json' }
        @{ Case = 'a splatted table'; Code = 'Get-Item @argument' }
        @{ Case = 'a value from the pipeline'; Code = '$files | Remove-Item' }
    ) {
        @(Find-Sample 'UseLiteralPath' $Code) | Should-BeCollection -Count 0
    }

    It 'reads no test' {
        @(Find-Sample 'UseLiteralPath' 'Get-Content $file' 'tests/A.Tests.ps1') | Should-BeCollection -Count 0
    }
}
