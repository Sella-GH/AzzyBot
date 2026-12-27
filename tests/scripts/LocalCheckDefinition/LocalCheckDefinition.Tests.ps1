#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckDefinition', 'LocalCheckParts'
}

Describe 'New-LocalCheckDefinition' {
    It 'puts the parts and steps of the project after the general ones' {
        $definition = New-TestDefinition
        $definition.Part.Name |
            Should-BeCollection @(
                'docs', 'workflows', 'powershell', 'shell', 'dockerfiles', 'pester', 'hooks', 'linux', 'build',
                'package', 'slow'
            )
        $definition.Step.Name[0] | Should-BeString 'gitleaks'
        $definition.Step.Name[-3..-1] | Should-BeCollection @('Build', 'Pack', 'Slow')
    }

    It 'takes a project that has only a name' {
        $definition = New-LocalCheckDefinition -InputObject @{ Name = 'small' }
        $definition.Part.Name |
            Should-BeCollection @('docs', 'workflows', 'powershell', 'shell', 'dockerfiles', 'pester', 'hooks', 'linux')
        $definition.Trigger.Count | Should-Be 0
        $definition.Publish | Should-BeCollection @()
        $definition.GitleaksConfiguration | Should-BeString ''
    }

    It 'keeps the workflows that publish' {
        (New-TestDefinition @{ Publish = 'release.yml', 'docker.yaml' }).Publish |
            Should-BeCollection @('release.yml', 'docker.yaml')
        (New-TestDefinition @{ Publish = 'release.yml' }).Publish | Should-BeCollection @('release.yml')
    }

    It 'keeps the reason why a step may be skipped, and gives the others none' {
        $definition = New-TestDefinition @{
            Step = @(@{ Name = 'Smoke test'; Part = 'build'; MaySkip = 'it needs a device'; Action = { } })
        }
        ($definition.Step | Where-Object Name -EQ 'Smoke test').MaySkip | Should-BeString 'it needs a device'
        ($definition.Step | Where-Object Name -EQ 'Smoke test').LogName | Should-BeString 'smoke-test.log'
        @($definition.Step | Where-Object { $_.Name -ne 'Smoke test' -and $_.MaySkip }) | Should-BeCollection -Count 0
    }

    It 'lets the project mark the general step on Linux, and marks no other step' {
        $definition = New-TestDefinition @{ MaySkip = @{ 'Script tests on Linux' = 'this machine has no Docker' } }
        ($definition.Step | Where-Object Name -EQ 'Script tests on Linux').MaySkip | Should-BeString 'this machine has no Docker'
        @($definition.Step | Where-Object MaySkip) | Should-BeCollection -Count 1
        @((New-TestDefinition).Step | Where-Object MaySkip) | Should-BeCollection -Count 0
    }

    It 'lets the project leave out the general step on Linux, whose action then only says so' {
        $definition = New-TestDefinition @{ LeaveOut = @{ 'Script tests on Linux' = 'a required check runs them' } }
        $step = $definition.Step | Where-Object Name -EQ 'Script tests on Linux'
        $step.MaySkip | Should-BeString 'a required check runs them'
        $step.Action | Should-Throw -ExceptionType ([System.NotSupportedException]) -ExceptionMessage 'the project leaves the step out'
        @($definition.Step | Where-Object MaySkip) | Should-BeCollection -Count 1
    }

    It 'gives the part all of a path every part that does not wait for its name' {
        $definition = New-TestDefinition @{ Path = @(@{ Pattern = 'every.txt'; Part = 'all' }) }
        $definition.Path[-1].Part |
            Should-BeCollection @(
                'docs', 'workflows', 'powershell', 'shell', 'dockerfiles', 'pester', 'hooks', 'linux', 'build',
                'package'
            )
    }

    It 'gives a path of the part <Part> with the tests <Test> the tests <Expected>' -ForEach @(
        @{ Part = 'pester'; Test = @(); Expected = @('All') }
        @{ Part = 'docs'; Test = @(); Expected = @('All') }
        @{ Part = 'all'; Test = @(); Expected = @('All') }
        @{ Part = 'all'; Test = @('None'); Expected = @('All') }
        @{ Part = 'tested'; Test = @(); Expected = @('All') }
        @{ Part = 'pester'; Test = @('Graph'); Expected = @('Graph') }
        @{ Part = 'shell'; Test = @(); Expected = @() }
    ) {
        $change = @{
            Part = @(@{ Name = 'tested'; Needs = 'pester' })
            Path = @(@{ Pattern = 'x'; Part = $Part; Test = $Test })
            Step = @()
        }
        (New-TestDefinition $change).Path[-1].Test | Should-BeCollection $Expected
    }

    It 'refuses <Case>' -ForEach @(
        @{ Case = 'an unknown key'; Change = @{ Steps = @() }; Message = '*unknown key Steps in a Project*' }
        @{
            Case = 'an unknown key of a step'
            Change = @{ Step = @(@{ Name = 'A'; Action = { }; Skip = 'x' }) }
            Message = '*unknown key Skip in a Step*'
        }
        @{ Case = 'a name that cannot be a folder'; Change = @{ Name = 'a/b' }; Message = "*has the name 'a/b'*" }
        @{ Case = 'the part name auto'; Change = @{ Part = @(@{ Name = 'auto' }) }; Message = "*names a part 'auto'*" }
        @{ Case = 'the part name all'; Change = @{ Part = @(@{ Name = 'all' }) }; Message = "*names a part 'all'*" }
        @{ Case = 'a part that exists already'; Change = @{ Part = @(@{ Name = 'docs' }) }; Message = '*names the part docs, which exists already*' }
        @{ Case = 'a part that needs no part'; Change = @{ Part = @(@{ Name = 'build'; Needs = 'gone' }) }; Message = '*part build needs gone, which is no part*' }
        @{ Case = 'a path with an unknown part'; Change = @{ Path = @(@{ Pattern = 'a'; Part = 'gone' }) }; Message = '*gives the path a the part gone*' }
        @{
            Case = 'a path with a part that waits for its name'
            Change = @{ Path = @(@{ Pattern = 'a'; Part = 'slow' }) }
            Message = '*gives the path a the part slow*'
        }
        @{ Case = 'a path without a pattern'; Change = @{ Path = @(@{ Part = 'build' }) }; Message = '*lacks the key Pattern in a Path*' }
        @{ Case = 'a path with other tests'; Change = @{ Path = @(@{ Pattern = 'a'; Test = 'tests/unit' }) }; Message = '*the tests tests/unit*' }
        @{
            Case = 'a step of an unknown part'
            Change = @{ Step = @(@{ Name = 'A'; Part = 'gone'; Action = { } }) }
            Message = "*gives the step A to 'gone'*"
        }
        @{
            Case = 'a step of two parts'
            Change = @{ Step = @(@{ Name = 'A'; Part = 'build', 'package'; Action = { } }) }
            Message = "*gives the step A to 'build, package'*"
        }
        @{
            Case = 'two steps with one log'
            Change = @{ Step = @(@{ Name = 'C++ build'; Action = { } }, @{ Name = 'C# build'; Action = { } }) }
            Message = "*gives a second step the log c-build.log, 'C# build'*"
        }
        @{
            Case = 'the name of a general step'
            Change = @{ Step = @(@{ Name = 'Pester'; Action = { } }) }
            Message = "*gives a second step the log pester.log, 'Pester'*"
        }
        @{
            Case = 'a step without a script block'
            Change = @{ Step = @(@{ Name = 'A'; Action = 'dotnet build' }) }
            Message = '*needs a script block as the action of the step A*'
        }
        @{
            Case = 'a step that may be skipped without a reason'
            Change = @{ Step = @(@{ Name = 'A'; Action = { }; MaySkip = $true }) }
            Message = '*needs the reason as the text of MaySkip in the step A*'
        }
        @{ Case = 'triggers that are a list'; Change = @{ Trigger = @('push') }; Message = '*in Trigger*' }
        @{ Case = 'a path in Publish'; Change = @{ Publish = '.github/workflows/release.yml' }; Message = '*in Publish*' }
        @{ Case = 'another file in Publish'; Change = @{ Publish = 'release' }; Message = '*in Publish*' }
        @{ Case = 'a number in Publish'; Change = @{ Publish = 1 }; Message = '*in Publish*' }
        @{ Case = 'the mark of another general step'; Change = @{ MaySkip = @{ 'Pester' = 'x' } }; Message = "*names the step 'Pester' in MaySkip*only 'Script tests on Linux'*" }
        @{ Case = 'the mark of a step of the project in MaySkip'; Change = @{ MaySkip = @{ 'Build' = 'x' } }; Message = "*names the step 'Build' in MaySkip*" }
        @{ Case = 'a mark that is a text'; Change = @{ MaySkip = 'Script tests on Linux' }; Message = '*needs a hashtable from the name of a general step*' }
        @{ Case = 'another general step that is left out'; Change = @{ LeaveOut = @{ 'gitleaks' = 'x' } }; Message = "*names the step 'gitleaks' in LeaveOut*only 'Script tests on Linux'*" }
        @{ Case = 'steps to leave out that are a text'; Change = @{ LeaveOut = 'Script tests on Linux' }; Message = '*needs a hashtable from the name of a general step to the reason in LeaveOut*' }
        @{
            Case = 'a step that is left out without a reason'
            Change = @{ LeaveOut = @{ 'Script tests on Linux' = ' ' } }
            Message = '*needs the reason as the text of LeaveOut*'
        }
        @{
            Case = 'a step that is left out and may be skipped'
            Change = @{ MaySkip = @{ 'Script tests on Linux' = 'x' }; LeaveOut = @{ 'Script tests on Linux' = 'x' } }
            Message = '*in MaySkip and in LeaveOut*'
        }
        @{
            Case = 'a mark without a text as its reason'
            Change = @{ MaySkip = @{ 'Script tests on Linux' = $true } }
            Message = '*needs the reason as the text of MaySkip in the step Script tests on Linux*'
        }
    ) {
        { New-LocalCheckDefinition -InputObject (New-TestProject $Change) } | Should-Throw -ExceptionMessage $Message
    }

    It 'refuses a project that is no hashtable' {
        { New-LocalCheckDefinition -InputObject $null } | Should-Throw -ExceptionMessage '*needs a hashtable*'
    }
}

Describe 'Get-LocalCheckDefinition' {
    It 'refuses a repository without a project module' {
        { Get-LocalCheckDefinition -Root (New-Repository 'none') } | Should-Throw -ExceptionMessage '*scripts/LocalCheckProject.psm1 is missing*'
    }

    It 'refuses a project module without the function' {
        $repository = New-Repository 'empty' @{ 'scripts/LocalCheckProject.psm1' = 'function Get-Other { }' }
        { Get-LocalCheckDefinition -Root $repository } | Should-Throw -ExceptionMessage '*exports no function Get-LocalCheckProject*'
    }

    It 'reads the project module of a repository' {
        $repository = New-Repository 'own' @{ 'scripts/LocalCheckProject.psm1' = "function Get-LocalCheckProject { return @{ Name = 'own' } }" }
        (Get-LocalCheckDefinition -Root $repository).Name | Should-BeString 'own'
    }
}

Describe 'The project module of this repository' {
    It 'has a rule for every path that git tracks, so that no known path falls back to every part' {
        $definition = Get-LocalCheckDefinition -Root $Root
        $unmatched = @(
            git -C $Root ls-files |
                Where-Object { -not (Get-LocalCheckPathNeed -Definition $definition -Path $_).Matched }
        )
        $unmatched | Should-BeCollection @()
    }
}
