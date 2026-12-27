#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckDefinition', 'LocalCheckRun'

    # The general steps would check this repository, so a run of these tests takes only the steps that it is given
    function script:Invoke-TestRun
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([hashtable[]]$Step, [string[]]$Part = @(), [string]$Repository = (New-Repository 'run'))

        $definition = New-TestDefinition @{ Step = $Step }
        $definition.Step = [pscustomobject[]]@($definition.Step | Where-Object { $_.Name -in $Step.Name })

        return Invoke-LocalCheckRun -Context (New-TestContext $definition $Repository $Part) 6> $null
    }

    function script:Invoke-TestStep
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([scriptblock]$Action, [string]$MaySkip = '')

        return Invoke-LocalCheckStep -Context (New-TestContext) -Step ([pscustomobject]@{
                Name = 'A step'
                Action = $Action
                MaySkip = $MaySkip
                LogName = 'a-step.log'
            }) 6> $null
    }
}

Describe 'New-LocalCheckContext' {
    It 'holds the definition, the root, the base, the parts, the Pester plan and a log folder that exists' {
        $context = New-TestContext -Part 'pester' -PesterFolder 'tests/scripts/GitCommand' -Base 'lower'
        $context.Definition.Name | Should-BeString 'sample'
        $context.Root | Should-BeString $Root
        $context.Base | Should-BeString 'lower'
        $context.Part | Should-BeCollection @('pester')
        $context.Pester.Pester | Should-BeCollection @('tests/scripts/GitCommand')
        Split-Path -Leaf $context.LogDirectory | Should-BeLikeString 'sample-*'
        Test-Path -LiteralPath $context.LogDirectory -PathType Container | Should-BeTrue
    }

    It 'holds the steps of its parts and the name of every row that a complete run has' {
        $definition = New-TestDefinition
        $context = New-TestContext $definition -Part 'build'
        $always = @($definition.Step | Where-Object { -not $_.Part })
        $context.Step.Name | Should-BeCollection (@($always.Name) + 'Build')
        $context.StepName | Should-BeCollection (@($always.Name) + 'Build' + 'Clean working tree')
    }
}

Describe 'Invoke-LocalCheckStep' {
    It 'keeps the result of a step and drops what a command of it printed' {
        $row = Invoke-TestStep { 'noise'; [pscustomobject]@{ Status = 'PASS'; Detail = 'three files' } }
        $row.Status | Should-BeString 'PASS'
        $row.Detail | Should-BeString 'three files'
    }

    It 'fails a step that throws, with the message' {
        $row = Invoke-TestStep { throw 'it broke' }
        $row.Status | Should-BeString 'FAIL'
        $row.Detail | Should-BeString 'it broke'
    }

    It 'skips a step that throws <Type>' -ForEach @(
        @{ Type = 'System.Net.WebException' }
        @{ Type = 'System.NotSupportedException' }
    ) {
        $exception = ($Type -as [type])::new('offline')
        $row = Invoke-TestStep { throw $exception }.GetNewClosure()
        $row.Status | Should-BeString 'SKIP'
        $row.Detail | Should-BeString 'offline'
        $row.MaySkip | Should-BeEmptyString
    }

    It 'fails a step that returns no result' {
        (Invoke-TestStep { }).Detail | Should-BeString 'the step returned no result'
        (Invoke-TestStep { 'only text' }).Status | Should-BeString 'FAIL'
    }

    It 'fails a step whose action returns <Case>' -ForEach @(
        @{ Case = 'a failure and then a pass'; Status = @('FAIL', 'PASS'); Detail = 'the step returned 2 results (FAIL, PASS), but an action returns one' }
        @{ Case = 'two passes'; Status = @('PASS', 'PASS'); Detail = 'the step returned 2 results (PASS, PASS), but an action returns one' }
        @{ Case = 'an unknown status'; Status = @('Failed'); Detail = "the step returned the unknown status 'Failed'" }
        @{ Case = 'an empty status'; Status = @(''); Detail = "the step returned the unknown status ''" }
    ) {
        $action = { $Status | ForEach-Object { [pscustomobject]@{ Status = $_; Detail = '' } } }.GetNewClosure()
        $row = Invoke-TestStep $action
        $row.Status | Should-BeString 'FAIL'
        $row.Detail | Should-BeString $Detail
    }

    It 'takes a result without a detail' {
        $row = Invoke-TestStep { [pscustomobject]@{ Status = 'PASS' } }
        $row.Status | Should-BeString 'PASS'
        $row.Detail | Should-BeEmptyString
    }

    Context 'the log of a failed step' {
        BeforeAll {
            $script:ci = $env:CI
        }
        AfterAll {
            $env:CI = $script:ci
        }

        It 'prints the last <Count> of 2100 lines <Case>' -ForEach @(
            @{ Case = 'outside CI'; Value = $null; Count = 30 }
            @{ Case = 'in CI'; Value = 'true'; Count = 2000 }
        ) {
            $env:CI = $Value
            $step = [pscustomobject]@{
                Name = 'A step'
                Action = {
                    Set-Content -LiteralPath $args[1] -Value (1..2100)
                    [pscustomobject]@{ Status = 'FAIL'; Detail = 'broken' }
                }
                MaySkip = ''
                LogName = 'a-step.log'
            }

            $lines = @(
                Invoke-LocalCheckStep -Context (New-TestContext) -Step $step 6>&1 | ForEach-Object { "$_" } |
                    Where-Object { $_ -match '^    \| \d+$' }
            )

            $lines.Count | Should-Be $Count
            $lines[0] | Should-BeString "    | $(2100 - $Count + 1)"
            $lines[-1] | Should-BeString '    | 2100'
        }
    }

    It 'shows an allowed skip as skipped, with the reason' {
        $row = Invoke-TestStep { [pscustomobject]@{ Status = 'SKIP'; Detail = 'no device' } } 'it needs a device'
        $row.Status | Should-BeString 'SKIP'
        $row.Detail | Should-BeString 'no device (allowed: it needs a device)'
        $row.MaySkip | Should-BeString 'it needs a device'
    }
}

Describe 'Invoke-LocalCheckRun' {
    BeforeAll {
        $script:Pass = { [pscustomobject]@{ Status = 'PASS'; Detail = '' } }

        function script:Get-LeavingAction
        {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('AvoidLooseLoopControl', '', Justification = 'The actions leave on purpose, to show what the run does with such a step (2026-12-25).')]
            [CmdletBinding()]
            [OutputType([scriptblock])]
            param(
                [Parameter(Mandatory)]
                [ValidateSet('break', 'continue')]
                [string]$Name
            )

            return @{ break = { break }; continue = { continue } }[$Name]
        }
    }

    It 'runs the steps without a part and those of the parts, in order, and the look at the working tree last' {
        $steps = @(
            @{ Name = 'First'; Action = $Pass }, @{ Name = 'Compile'; Part = 'build'; Action = $Pass },
            @{ Name = 'Late'; Part = 'slow'; Action = $Pass }
        )
        (Invoke-TestRun $steps).Step | Should-BeCollection @('First', 'Clean working tree')
        (Invoke-TestRun $steps 'build').Step | Should-BeCollection @('First', 'Compile', 'Clean working tree')
        (Invoke-TestRun $steps 'slow', 'build').Step | Should-BeCollection @('First', 'Compile', 'Late', 'Clean working tree')
    }

    It 'runs every step after a failure' {
        $rows = Invoke-TestRun @(@{ Name = 'Broken'; Action = { throw 'x' } }, @{ Name = 'Next'; Action = $Pass })
        $rows.Status | Should-BeCollection @('FAIL', 'PASS', 'PASS')
    }

    It 'fails a step that ends with <Name> and runs the next one' -ForEach @(
        @{ Name = 'break' }
        @{ Name = 'continue' }
    ) {
        $rows = Invoke-TestRun @(
            @{ Name = 'Leaver'; Action = (Get-LeavingAction -Name $Name) }, @{ Name = 'Next'; Action = $Pass }
        )
        $rows.Step | Should-BeCollection @('Leaver', 'Next', 'Clean working tree')
        $rows.Status | Should-BeCollection @('FAIL', 'PASS', 'PASS')
        $rows[0].Detail | Should-BeString 'the step left its action with break or continue'
    }

    It 'gives a step the context and its log, and runs it from the root of the repository' {
        $repository = New-Repository 'where'
        $step = @{ Name = 'Where'; Action = { param($Context, $Log) [pscustomobject]@{ Status = 'PASS'; Detail = "$($Context.Definition.Name)|$(Split-Path -Leaf $Log)|$(Split-Path -Leaf (Get-Location).Path)" } } }
        $before = (Get-Location).Path
        (Invoke-TestRun @($step) -Repository $repository)[0].Detail | Should-BeString "sample|where.log|$(Split-Path -Leaf $repository)"
        (Get-Location).Path | Should-BeString $before
    }

    It 'fails when a step <Case>' -ForEach @(
        @{
            Case = 'leaves a new file'
            Action = { Set-Content 'left-behind.txt' 'x'; [pscustomobject]@{ Status = 'PASS'; Detail = '' } }
        }
        @{
            Case = 'changes a submodule that .gitmodules ignores'
            Action = { Set-Content 'sub/inner.txt' 'other'; [pscustomobject]@{ Status = 'PASS'; Detail = '' } }
        }
        @{
            Case = 'changes a tracked file'
            Action = { Set-Content 'keep.txt' 'other'; [pscustomobject]@{ Status = 'PASS'; Detail = '' } }
        }
    ) {
        $repository = New-Repository 'writer'
        if ($Case -like '*submodule*')
        {
            Add-IgnoredSubmodule $repository
        }
        $rows = Invoke-TestRun @(@{ Name = 'Writer'; Action = $Action }) -Repository $repository
        $rows[-1].Status | Should-BeString 'FAIL'
        $rows[-1].Detail | Should-BeString 'the run changed or left 1 file(s). Ignore or remove them'
    }

    It 'does not blame the run for what was there before' {
        $repository = New-Repository 'dirty'
        Set-RepositoryFile $repository 'mine.txt' 'x'
        (Invoke-TestRun @(@{ Name = 'Reader'; Action = $Pass }) -Repository $repository)[-1].Status | Should-BeString 'PASS'
    }
}

Describe 'Get-LocalCheckFailure' {
    BeforeAll {
        $script:Rows = @(
            [pscustomobject]@{ Step = 'a'; Status = 'PASS'; MaySkip = '' }
            [pscustomobject]@{ Step = 'b'; Status = 'SKIP'; MaySkip = '' }
            [pscustomobject]@{ Step = 'c'; Status = 'SKIP'; MaySkip = 'a reason' }
            [pscustomobject]@{ Step = 'd'; Status = 'FAIL'; MaySkip = '' }
            [pscustomobject]@{ Step = 'e'; Status = 'Failed'; MaySkip = '' }
        )
    }

    It 'fails on everything but PASS and SKIP without -Strict, and on every SKIP with it' {
        (Get-LocalCheckFailure -Row $Rows).Step | Should-BeCollection @('d', 'e')
        (Get-LocalCheckFailure -Row $Rows -Strict).Step | Should-BeCollection @('b', 'c', 'd', 'e')
        Get-LocalCheckFailure -Row @() | Should-BeCollection -Count 0
    }
}
