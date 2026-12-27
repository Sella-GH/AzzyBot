#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'PowerShellRuleOperator'
    . (Join-Path $PSScriptRoot '../PowerShellRuleTestHelpers.ps1')
}

Describe 'Find-AvoidNestedAssignmentFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'an assignment in a condition of if'; Code = 'if ($a = Get-A) { }' }
        @{ Case = 'an assignment inside an expression'; Code = '($a = Get-A).Count' }
        @{ Case = 'a chain'; Code = '$a = $b = 1' }
        @{ Case = 'an assignment in a condition inside a loop'; Code = 'while ($true) { if (($a = 1) -gt 0) { } }' }
    ) {
        @(Find-Sample 'AvoidNestedAssignment' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'statements'; Code = '$a = 1', 'if ($a) { $b += 2 }', '$c = if ($a) { $d = 1; $d }' }
        @{ Case = 'the condition of while'; Code = 'while (($line = $reader.ReadLine()) -ne $null) { }' }
        @{ Case = 'the conditions of do'; Code = 'do { } while ($a = Get-A)', 'do { } until ($b = Get-B)' }
        @{ Case = 'the head of for'; Code = 'for ($i = 0; $i -lt 3; $i += 1) { }' }
    ) {
        @(Find-Sample 'AvoidNestedAssignment' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-UseOperatorBracketsFinding' {
    It 'reports <Case>' -ForEach @(
        @{ Case = 'a comma list in front of +'; Code = '$x = @("a", "b" + "c")' }
        @{ Case = '-f in front of +'; Code = '$x = "{0}" -f $a + "b"' }
        @{ Case = '-join behind +'; Code = '$x = $a + $b -join ","' }
        @{ Case = '?? beside -eq'; Code = '$x = $a ?? 1 -eq 2' }
        @{ Case = '-band beside -eq'; Code = '$x = $a -band 4 -eq 4' }
        @{ Case = '-split beside -contains'; Code = '$x = $a -split "," -contains "b"' }
        @{ Case = 'two special operators'; Code = '$x = $a -bor $b -band $c' }
        @{ Case = 'a comma list in front of -join'; Code = '$x = $a, $b -join ","' }
        @{ Case = 'a comma list beside -eq'; Code = '$x = $a -eq 1, 2' }
    ) {
        @(Find-Sample 'UseOperatorBrackets' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Case>' -ForEach @(
        @{ Case = 'a comma list behind -f'; Code = '$x = "{0}{1}" -f $a, $b' }
        @{ Case = 'comma lists behind -in and -notin'; Code = '$x = $a -in 1, 2', '$y = $a -cnotin 1, 2' }
        @{ Case = 'comma lists behind -replace and -split'; Code = '$x = $a -creplace "a", "b"', '$y = $a -isplit ",", 2' }
        @{ Case = 'a chain of one operator'; Code = '$x = $a -bor $b -bor $c', '$y = $a ?? $b ?? $c', '$z = $a -replace "a" -replace "b"' }
        @{ Case = 'brackets'; Code = '$x = ($a -band 4) -eq 4', '$y = @(("a" + "b"), "c")' }
        @{ Case = 'other operators beside each other'; Code = '$x = $a + 1 -gt 2 -and $b' }
        @{ Case = 'a comma list alone'; Code = '$x = "a", "b"', 'Get-A -Name "a", "b"' }
    ) {
        @(Find-Sample 'UseOperatorBrackets' $Code) | Should-BeCollection -Count 0
    }
}

Describe 'Find-AvoidShortObjectTypeFinding' {
    It 'reports <Code>' -ForEach @(
        @{ Code = '$a -is [pscustomobject]' }
        @{ Code = '$a -isnot [psobject]' }
        @{ Code = '$a -is [PSObject]' }
    ) {
        @(Find-Sample 'AvoidShortObjectType' $Code) | Should-BeCollection -Count 1
    }

    It 'allows <Code>' -ForEach @(
        @{ Code = '$a -is [System.Management.Automation.PSCustomObject]' }
        @{ Code = '$a = [pscustomobject]@{ Name = 1 }' }
        @{ Code = '$a -as [pscustomobject]' }
    ) {
        @(Find-Sample 'AvoidShortObjectType' $Code) | Should-BeCollection -Count 0
    }
}
