#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleFlow'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-AvoidLooseLoopControlFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'break in ForEach-Object'; Code = 'foreach ($a in $b) { $a | ForEach-Object { break } }' }
        @{ Case = 'continue in Where-Object'; Code = '$a | Where-Object { continue }' }
        @{ Case = 'break in a function that a loop calls'; Code = 'while ($true) { function Stop-A { break } }' }
        @{ Case = 'continue in a trap'; Code = 'trap { continue }' }
    ) {
        @(Find-Sample 'AvoidLooseLoopControl' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{
            Case = 'loops of every kind'
            Code = 'foreach ($a in 1) { break }', 'for (;;) { continue }', 'while (1) { break }',
            'do { break } while (1)', 'do { continue } until (1)'
        }
        @{ Case = 'a switch'; Code = 'switch (1) { 1 { break } }' }
        @{ Case = 'a condition inside a loop'; Code = 'while (1) { try { if ($a) { break } } catch { continue } }' }
    ) {
        @(Find-Sample 'AvoidLooseLoopControl' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidPipelineChainFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a chain with &&'; Code = 'git add . && git commit' }
        @{ Case = 'a chain with ||'; Code = 'git add . || exit 1' }
        @{ Case = 'a longer chain once'; Code = 'a && b || c' }
    ) {
        @(Find-Sample 'AvoidPipelineChain' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a pipe'; Code = 'git log | Select-Object -First 1' }
        @{ Case = 'the logical operators'; Code = 'if ($a -and $b -or $c) { }' }
        @{ Case = 'the chain in a text for a person'; Code = 'Write-Host "git add . && git commit"' }
    ) {
        @(Find-Sample 'AvoidPipelineChain' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidErrorSignFinding' {
    It 'reports <Code>' -ForEach @(
        @{ Code = 'if (-not $?) { }' }
        @{ Code = '$Error[0]' }
        @{ Code = '$global:Error.Clear()' }
    ) {
        @(Find-Sample 'AvoidErrorSign' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Code>' -ForEach @(
        @{ Code = 'try { } catch { $_ }' }
        @{ Code = '$errors = @()' }
        @{ Code = '$result.Error' }
        @{ Code = '$script:Error = 1' }
    ) {
        @(Find-Sample 'AvoidErrorSign' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidPipedListFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a variable'; Code = '$a | ForEach-Object { $_ }' }
        @{ Case = 'a member'; Code = '(Get-Item "a").Name | ForEach-Object { $_ }' }
        @{ Case = 'what a method returns'; Code = '$a.Split(",") | ForEach-Object { $_ }' }
        @{ Case = 'a variable in brackets and an alias'; Code = '($a) | % { $_ }' }
        @{ Case = 'two statements in brackets'; Code = '@($a; $b) | foreach { $_ }' }
        @{ Case = 'a chain in brackets'; Code = '@($a | Where-Object { $_ }) | ForEach-Object { $_ }' }
    ) {
        @(Find-Sample 'AvoidPipedList' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'the output of a command'; Code = 'Get-ChildItem | ForEach-Object { $_ }' }
        @{ Case = 'one command in brackets'; Code = '(Get-ChildItem) | ForEach-Object { $_ }' }
        @{ Case = 'one command in @() and in $()'; Code = '@(git status) | ForEach-Object { $_ }', '$(Get-Content "a") | ForEach-Object { $_ }' }
        @{ Case = 'a chain that begins with another command'; Code = '$a | Where-Object { $_ } | ForEach-Object { $_ }' }
        @{ Case = 'blocks that run in parallel'; Code = '$a | ForEach-Object -Parallel { $_ } -ThrottleLimit 2' }
        @{ Case = 'a range'; Code = '1..3 | ForEach-Object { $_ }' }
        @{ Case = 'the statement'; Code = 'foreach ($b in $a) { $b }' }
    ) {
        @(Find-Sample 'AvoidPipedList' $Code) | Should-BeCollection -Count 0
    }

    It 'reads no test' {
        @(Find-Sample 'AvoidPipedList' '$a | ForEach-Object { $_ }' 'tests/A.Tests.ps1') | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseCatchTypeFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a catch without a type'; Code = 'try { a } catch { $null }', 'b' }
        @{ Case = 'RuntimeException'; Code = 'try { a } catch [System.Management.Automation.RuntimeException] { $null }', 'b' }
        @{ Case = 'Exception, which takes every error'; Code = 'try { a } catch [Exception] { $null }', 'b' }
        @{ Case = 'SystemException with its namespace'; Code = 'try { a } catch [System.SystemException] { $null }', 'b' }
        @{
            Case = 'RuntimeException beside another type'
            Code = 'try { a } catch [System.IO.IOException], [RuntimeException] { }', 'b'
        }
        @{ Case = 'a comment outside the block'; Code = '# a reason', 'try { a } catch { }', 'b' }
        @{ Case = 'the last block of a function'; Code = 'function Get-A { try { a } catch { } }' }
        @{ Case = 'a try inside the last statement'; Code = 'if ($a) { try { a } catch { } }' }
    ) {
        @(Find-Sample 'UseCatchType' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a named type'; Code = 'try { a } catch [System.IO.IOException] { }', 'b' }
        @{ Case = 'a bare throw'; Code = 'try { a } catch { throw }', 'b' }
        @{
            Case = 'a new error'
            Code = 'try { a } catch { if ($b) { throw [System.InvalidOperationException]::new("no", $_.Exception) } }', 'b'
        }
        @{ Case = 'the error that a cmdlet passes on'; Code = 'try { a } catch { $PSCmdlet.ThrowTerminatingError($_) }', 'b' }
        @{ Case = 'a comment with the reason'; Code = 'try { a }', 'catch', '{', '    # a reason', '}', 'b' }
        @{ Case = 'the last block of a started script'; Code = 'a', 'try { b } catch { exit 2 }' }
    ) {
        @(Find-Sample 'UseCatchType' $Code) | Should-BeCollection -Count 0
    }

    It 'takes the last block of a module for one that can swallow too' {
        @(Find-Sample 'UseCatchType' 'try { a } catch { }' 'scripts/a.psm1') | Should-BeCollection -Count 1
    }

    It 'reads no test' {
        @(Find-Sample 'UseCatchType' @('try { a } catch { }', 'b') 'tests/A.Tests.ps1') | Should-BeCollection -Count 0
    }
}
