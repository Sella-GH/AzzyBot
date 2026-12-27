#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    # The steps come first, because the definition takes the loaded module, which the mocks then reach
    Import-ScriptModule 'LocalCheckSteps', 'LocalCheckRun', 'LocalCheckDefinition'

    $script:Context = New-TestContext

    function script:New-RepositoryContext
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([hashtable]$File = @{}, [hashtable]$Project = @{})

        return New-TestContext (New-TestDefinition $Project) (New-Repository 'steps' $File)
    }
}

Describe 'Invoke-GitleaksStep' {
    It 'runs over the history of the repository and fails on a finding' {
        Mock -ModuleName LocalCheckSteps Install-PinnedTool { 'the-gitleaks' }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 0 }
        $own = New-RepositoryContext
        (Invoke-GitleaksStep $own (New-LogFile)).Status | Should-BeString 'PASS'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'the-gitleaks' -and $Arguments[0] -eq 'git' -and '--config' -notin $Arguments
        }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 1 }
        (Invoke-GitleaksStep $own (New-LogFile)).Status | Should-BeString 'FAIL'
    }

    It 'takes the configuration of the project' {
        Mock -ModuleName LocalCheckSteps Install-PinnedTool { 'the-gitleaks' }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 0 }
        $own = New-RepositoryContext @{ 'tools/gitleaks.toml' = 'x' } @{ GitleaksConfiguration = 'tools/gitleaks.toml' }
        $null = Invoke-GitleaksStep $own (New-LogFile)
        Should-Invoke Invoke-Logged -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join ' ') -like '*--config*gitleaks.toml*'
        }
    }

    It 'fails on a shallow clone, whose history is not whole' {
        Mock -ModuleName LocalCheckSteps Install-PinnedTool { 'the-gitleaks' }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 0 }
        $own = New-RepositoryContext
        $head = git -C $own.Root rev-parse HEAD
        # Git takes a repository with this file for a shallow one
        Set-Content -LiteralPath (Join-Path $own.Root '.git/shallow') -Value $head
        $result = Invoke-GitleaksStep $own (New-LogFile)
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeLikeString '*shallow*'
        Should-NotInvoke Invoke-Logged -ModuleName LocalCheckSteps
    }

    It 'finds a planted secret' -Tag 'Network' {
        # In two halves, so that the scan of this repository does not find it here
        $secret = 'ghp_' + 'x9Kq2Lw7Rt5Yb3Nm8Vc1Zs6Df4Gh0JpQaWeR'
        $own = New-RepositoryContext @{ 'settings.txt' = "token = `"$secret`"" }
        Push-Location $own.Root
        try
        {
            (Invoke-GitleaksStep $own (New-LogFile)).Status | Should-BeString 'FAIL'
        }
        finally
        {
            Pop-Location
        }
    }
}

Describe 'Invoke-DocsCheckStep' {
    It 'runs the check of the repository and fails on findings' {
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 0 }
        (Invoke-DocsCheckStep $Context (New-LogFile)).Status | Should-BeString 'PASS'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join ' ') -like '*Test-Documentation.ps1*'
        }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 1 }
        (Invoke-DocsCheckStep $Context (New-LogFile)).Status | Should-BeString 'FAIL'
    }

    It 'passes with a notice and shows it' {
        Mock -ModuleName LocalCheckSteps Invoke-Logged {
            Add-Content -Path $Log -Value '> pwsh', 'docs/a.md:1: [size] notice: 23204 of 25600 bytes', 'docs-check: OK, 3 files checked'
            0
        }
        $output = @(Invoke-DocsCheckStep $Context (New-LogFile) 6>&1)
        $output.Count | Should-Be 2
        "$($output[0])" | Should-BeString '    | docs/a.md:1: [size] notice: 23204 of 25600 bytes'
        $output[1].Status | Should-BeString 'PASS'
        $output[1].Detail | Should-BeString '1 page(s) to split soon'
    }
}

Describe 'Invoke-DocsCoverageStep' {
    It 'counts and prints the findings without failing' {
        $repository = New-RepositoryWithOrigin 'coverage'
        $own = New-TestContext (New-TestDefinition) $repository
        Mock -ModuleName LocalCheckSteps Invoke-Logged {
            Add-Content -Path $Log -Value '> pwsh', 'documentation-coverage-check: docs/a.md: covers scripts/x.ps1', 'documentation-coverage-check: 1 finding(s).'
            0
        }
        $output = @(Invoke-DocsCoverageStep $own (New-LogFile) 6>&1)
        $output[-1].Status | Should-BeString 'PASS'
        $output[-1].Detail | Should-BeLikeString '1 to settle before the merge*'
        "$($output[0])" | Should-BeLikeString '*docs/a.md: covers scripts/x.ps1'
    }

    It 'fails when the check itself fails' {
        $own = New-TestContext (New-TestDefinition) (New-RepositoryWithOrigin 'coverage')
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 2 }
        (Invoke-DocsCoverageStep $own (New-LogFile)).Detail | Should-BeString 'exit code 2'
    }
}

Describe 'the steps that compare with the base' {
    BeforeAll {
        $script:BaseStep = 'Invoke-DocsCoverageStep', 'Invoke-ConventionsStep', 'Invoke-BritishSpellingStep'
    }

    It 'skip <_> in a clone with a remote and without origin/<Base>' -ForEach 'Invoke-DocsCoverageStep',
    'Invoke-ConventionsStep', 'Invoke-BritishSpellingStep' {
        $repository = New-RepositoryWithOrigin 'incomplete'
        git -C $repository branch lower
        $result = & $_ (New-TestContext (New-TestDefinition) $repository -Base 'lower') (New-LogFile)
        $result.Status | Should-BeString 'SKIP'
        $result.Detail | Should-BeLikeString 'origin/lower not found*'
    }

    It 'skip <_> in a repository without a remote and without the branch' -ForEach 'Invoke-DocsCoverageStep',
    'Invoke-ConventionsStep', 'Invoke-BritishSpellingStep' {
        $result = & $_ (New-TestContext (New-TestDefinition) (New-Repository 'steps') -Base 'other') (New-LogFile)
        $result.Status | Should-BeString 'SKIP'
        $result.Detail | Should-BeLikeString 'other not found*'
    }

    It 'pass over an empty change on the base branch of a repository without a remote' {
        $repository = New-Repository 'alone'
        Copy-Item -LiteralPath $script:Scripts -Destination $repository -Recurse
        git -C $repository add --all
        git -C $repository commit --quiet --message scripts
        $context = New-TestContext (New-TestDefinition) $repository
        Push-Location $repository
        try
        {
            foreach ($step in $script:BaseStep)
            {
                $log = New-LogFile
                (& $step $context $log).Status | Should-BeString 'PASS' -Because ((Get-Content -LiteralPath $log) -join "`n")
            }
        }
        finally
        {
            Pop-Location
        }
    }
}

Describe 'Invoke-ConventionsStep' {
    It 'compares with the base of the run' {
        $repository = New-RepositoryWithOrigin 'conventions'
        git -C $repository push --quiet origin HEAD:refs/heads/lower 2> $null
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 0 }
        (Invoke-ConventionsStep (New-TestContext (New-TestDefinition) $repository -Base 'lower') (New-LogFile)).Status |
            Should-BeString 'PASS'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join ' ') -like '*Test-Conventions.ps1 -Path * -Base origin/lower'
        }
    }
}

Describe 'Invoke-BritishSpellingStep' {
    It 'compares with the base of the run and fails on findings' {
        $repository = New-RepositoryWithOrigin 'spelling'
        git -C $repository push --quiet origin HEAD:refs/heads/lower 2> $null
        $own = New-TestContext (New-TestDefinition) $repository -Base 'lower'
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 0 }
        (Invoke-BritishSpellingStep $own (New-LogFile)).Status | Should-BeString 'PASS'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join ' ') -like '*Test-BritishSpelling.ps1 -Path * -Base origin/lower'
        }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 1 }
        (Invoke-BritishSpellingStep $own (New-LogFile)).Status | Should-BeString 'FAIL'
    }
}

Describe 'Invoke-WorkflowTriggersStep' {
    It 'allows the triggers of the project module and names every other one' {
        $own = New-RepositoryContext @{ '.github/workflows/ci.yml' = 'on: push'; '.github/workflows/other.yaml' = 'on: workflow_dispatch' }
        $result = Invoke-WorkflowTriggersStep $own (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString '2 workflows'
        Set-RepositoryFile $own.Root '.github/workflows/other.yaml' 'on: push'
        $result = Invoke-WorkflowTriggersStep $own (New-LogFile)
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'other.yaml: push is not allowed'
    }
}

Describe 'Invoke-WorkflowFormStep' {
    It 'reads the workflows and the actions and names the count of the findings' {
        $own = New-RepositoryContext @{
            '.github/workflows/ci.yml' = "name: CI`non: workflow_call"
            '.github/actions/build/action.yml' = "name: Build`nruns:"
            '.github/actions/build/data.yml' = 'uses: owner/name@v1'
        }
        $result = Invoke-WorkflowFormStep $own (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString '2 files'
        Set-RepositoryFile $own.Root '.github/actions/build/action.yml' 'name: Build', 'runs:', '  steps:', '    - uses: owner/name@v1'
        $log = New-LogFile
        $result = Invoke-WorkflowFormStep $own $log
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString '1 findings in the log'
        Get-Content -LiteralPath $log | Should-BeLikeString '.github/actions/build/action.yml:4: pin: owner/name@v1 is not pinned*'
    }

    It 'takes the own repository from origin' {
        $own = New-RepositoryContext @{ '.github/workflows/ci.yml' = "name: CI`njobs:`n  a:`n    name: A`n    permissions: {}`n    uses: owner/name/.github/workflows/b.yml@$('a' * 40)`non: workflow_call" }
        (Invoke-WorkflowFormStep $own (New-LogFile)).Status | Should-BeString 'FAIL'
        git -C $own.Root remote add origin https://github.com/owner/name.git
        (Invoke-WorkflowFormStep $own (New-LogFile)).Status | Should-BeString 'PASS'
    }
}

Describe 'Invoke-WorkflowPinStep' {
    BeforeAll {
        $script:OldPin = "uses: owner/name@$('a' * 40) # v1.0.0"
        $script:NewPin = "uses: owner/name@$('b' * 40) # v2.0.0"
    }

    BeforeEach {
        $own = New-RepositoryContext @{ '.github/workflows/ci.yml' = $OldPin }
        git -C $own.Root switch --quiet --create change
        Mock -ModuleName LocalCheckSteps Get-WorkflowPinProblem { }
    }

    It 'asks nothing when the change moves a pin only' {
        Set-RepositoryFile $own.Root '.github/workflows/ci.yml' 'name: CI', $OldPin
        $result = Invoke-WorkflowPinStep $own (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString 'no changed pin'
        Should-Invoke Get-WorkflowPinProblem -ModuleName LocalCheckSteps -Times 0 -Exactly
    }

    It 'asks about a changed pin alone, with the advisories that the project accepts' {
        $address = 'https://github.com/advisories/GHSA-aaaa-bbbb-cccc'
        Set-RepositoryFile $own.Root '.github/workflows/ci.yml' $OldPin, $NewPin
        Set-RepositoryFile $own.Root 'scripts/checks.json' (
            '{ "workflowPins": { "advisories": [{ "address": "' + $address + '", "reason": "a", "date": "2026-12-25" }] } }')
        $result = Invoke-WorkflowPinStep $own (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString '1 changed pins'
        Should-Invoke Get-WorkflowPinProblem -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter {
            $WorkflowPin.Count -eq 1 -and $WorkflowPin[0].Version -ceq 'v2.0.0' -and $Accepted[0].Reason -ceq 'a' -and -not $Complete
        }
    }

    It 'fails on a finding and writes it to the log' {
        Mock -ModuleName LocalCheckSteps Get-WorkflowPinProblem { 'ci.yml:1: wrong' }
        Set-RepositoryFile $own.Root '.github/workflows/ci.yml' $NewPin
        $log = New-LogFile
        $result = Invoke-WorkflowPinStep $own $log
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString '1 findings in the log'
        Get-Content -LiteralPath $log | Should-BeString 'ci.yml:1: wrong'
    }

    It 'is skipped without the base' {
        git -C $own.Root remote add origin https://example.test/a.git
        (Invoke-WorkflowPinStep $own (New-LogFile)).Status | Should-BeString 'SKIP'
    }
}

Describe 'Invoke-LineEndingStep' {
    It 'fails on a file with other line endings than .gitattributes says' {
        $own = New-RepositoryContext @{ '.gitattributes' = '*.sh text eol=lf'; 'a.sh' = "one`ntwo`n" }
        (Invoke-LineEndingStep $own (New-LogFile)).Status | Should-BeString 'PASS'
        [System.IO.File]::WriteAllText((Join-Path $own.Root 'a.sh'), "one`r`ntwo`r`n")
        $log = New-LogFile
        $result = Invoke-LineEndingStep $own $log
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString '1 files in the log'
        Get-Content -LiteralPath $log | Should-BeLikeString 'a.sh: the working copy has CRLF*'
    }
}

Describe 'Invoke-ShellCheckStep' {
    BeforeEach {
        $script:Shell = New-RepositoryContext @{
            'scripts/a.sh' = 'true'
            'scripts/a.ps1' = 'x'
            '.githooks/pre-commit' = 'true'
            'gone.sh' = 'true'
            '.gitignore' = 'ignored.sh'
        }
        Push-Location $Shell.Root
    }

    AfterEach {
        Pop-Location
    }

    It 'reads the tracked and untracked scripts and the hooks, and no ignored, deleted or other file' {
        Remove-Item 'gone.sh'
        Set-Content 'ignored.sh' 'true'
        Set-Content 'new.sh' 'true'
        Mock -ModuleName LocalCheckSteps Install-PinnedTool { 'the-shellcheck' }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 0 }
        $result = Invoke-ShellCheckStep $Shell (New-LogFile)
        $result.Detail | Should-BeString '3 scripts'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'the-shellcheck' -and
            ($Arguments -join ' ') -eq (
                '--norc --enable=all --external-sources --source-path=SCRIPTDIR --format=gcc ' +
                '.githooks/pre-commit new.sh scripts/a.sh') -and
            $null -eq $Environment.SHELLCHECK_OPTS
        }
    }

    It 'fails on a finding in <_>' -Tag 'Network' -ForEach 'scripts/planted.sh', '.githooks/planted' {
        Set-RepositoryFile $Shell.Root $_ @('#!/bin/sh', 'cat $1')
        $log = New-LogFile
        (Invoke-ShellCheckStep $Shell $log).Status | Should-BeString 'FAIL'
        Get-Content -Raw $log | Should-MatchString "$([regex]::Escape($_)):2:5: .*SC2086"
    }

    It 'fails on a finding of an optional check' -Tag 'Network' {
        Set-RepositoryFile $Shell.Root 'scripts/optional.sh' @('#!/usr/bin/env bash', '[ -f a.txt ]')
        $log = New-LogFile
        (Invoke-ShellCheckStep $Shell $log).Status | Should-BeString 'FAIL'
        Get-Content -Raw $log | Should-MatchString 'scripts/optional\.sh:2:1: .*SC2292'
    }
}

Describe 'the steps over files whose names differ only in capital letters' {
    It 'gives ShellCheck both' {
        $context = New-RepositoryContext @{ 'a.sh' = 'true' }
        Set-RepositoryFile $context.Root 'A.sh' 'true'
        Mock -ModuleName LocalCheckSteps Invoke-Git { 'a.sh'; 'A.sh' }
        Mock -ModuleName LocalCheckSteps Install-PinnedTool { 'the-shellcheck' }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 0 }
        (Invoke-ShellCheckStep $context (New-LogFile)).Detail | Should-BeString '2 scripts'
    }

    It 'gives the check of the form both' {
        $context = New-RepositoryContext @{ '.github/workflows/a.yml' = 'on: push' }
        Set-RepositoryFile $context.Root '.github/workflows/A.yml' 'on: push'
        Mock -ModuleName LocalCheckSteps Invoke-Git { '.github/workflows/a.yml'; '.github/workflows/A.yml' }
        Mock -ModuleName LocalCheckSteps Get-WorkflowFormProblem { }
        (Invoke-WorkflowFormStep $context (New-LogFile)).Detail | Should-BeString '2 files'
    }
}

Describe 'Invoke-ShellFormStep' {
    BeforeEach {
        Mock -ModuleName LocalCheckSteps Install-PinnedTool { 'the-shfmt' }
    }

    It 'runs the check of the shell scripts over the repository and names the version of shfmt' {
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 0 }
        $result = Invoke-ShellFormStep $Context (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-MatchString '^shfmt \d+\.\d+\.\d+$'
        Should-Invoke Install-PinnedTool -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter { $Name -eq 'shfmt' }
        Should-Invoke Invoke-Logged -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join ' ') -like "*-File scripts/Test-Shell.ps1 -Path $($Context.Root)"
        }
    }

    It 'fails when the check ends with the exit code <_>' -ForEach 1, 2 {
        $code = $_
        Mock -ModuleName LocalCheckSteps Invoke-Logged { $code }
        (Invoke-ShellFormStep $Context (New-LogFile)).Status | Should-BeString 'FAIL'
    }
}

Describe 'Invoke-ExecutableBitStep' {
    It 'fails for a script and a hook without the mode in the index, and passes once they have it' {
        $own = New-RepositoryContext @{ 'a.sh' = 'true'; '.githooks/pre-commit' = 'true'; 'b.ps1' = 'x' }
        $result = Invoke-ExecutableBitStep $own (New-LogFile)
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeString 'not executable in the index: .githooks/pre-commit, a.sh'
        git -C $own.Root update-index --chmod=+x a.sh .githooks/pre-commit
        $result = Invoke-ExecutableBitStep $own (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeString '2 scripts'
    }

    It 'wants the file that other scripts source without the executable bit' {
        $own = New-RepositoryContext @{ 'lib/ops-common.sh' = 'true'; 'common.sh' = 'true' }
        git -C $own.Root update-index --chmod=+x lib/ops-common.sh
        $log = New-LogFile
        $result = Invoke-ExecutableBitStep $own $log
        $result.Status | Should-BeString 'FAIL'
        $result.Detail |
            Should-BeString 'not executable in the index: common.sh. executable in the index: lib/ops-common.sh'
        Get-Content -LiteralPath $log | Should-BeCollection @(
            'common.sh is not executable. Run: git update-index --chmod=+x common.sh'
            'lib/ops-common.sh is only sourced and must not be executable. Run: git update-index --chmod=-x lib/ops-common.sh'
        )
        git -C $own.Root update-index --chmod=+x common.sh
        git -C $own.Root update-index --chmod=-x lib/ops-common.sh
        (Invoke-ExecutableBitStep $own (New-LogFile)).Status | Should-BeString 'PASS'
    }
}

Describe 'Invoke-ScriptAnalyzerStep' {
    It 'runs the PowerShell check and fails on findings' {
        $repository = New-RepositoryWithOrigin 'analyser'
        git -C $repository push --quiet origin HEAD:refs/heads/lower 2> $null
        Mock -ModuleName LocalCheckSteps Install-PinnedModule { }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 1 }
        $context = New-TestContext (New-TestDefinition) $repository -Base 'lower'
        (Invoke-ScriptAnalyzerStep $context (New-LogFile)).Status |
            Should-BeString 'FAIL'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckSteps -Times 1 -Exactly -ParameterFilter {
            ($Arguments -join ' ') -like '*Test-PowerShell.ps1 -Path * -Base origin/lower'
        }
    }
}

Describe 'Invoke-GitHookTestsStep' {
    It 'skips without bash and fails when a test failed' {
        Mock -ModuleName LocalCheckSteps Find-Bash { $null }
        (Invoke-GitHookTestsStep $Context (New-LogFile)).Status | Should-BeString 'SKIP'
        Mock -ModuleName LocalCheckSteps Find-Bash { 'bash' }
        Mock -ModuleName LocalCheckSteps Invoke-Logged { 1 }
        (Invoke-GitHookTestsStep $Context (New-LogFile)).Status | Should-BeString 'FAIL'
    }
}

Describe 'the general steps in a run' {
    It 'skip <Step> without a network and fail it on a wrong checksum' -ForEach @(
        @{ Step = 'gitleaks'; Module = 'LocalCheckSteps' }
        @{ Step = 'actionlint'; Module = 'LocalCheckActionlint' }
        @{ Step = 'ShellCheck'; Module = 'LocalCheckSteps' }
        @{ Step = 'Shell form'; Module = 'LocalCheckSteps' }
    ) {
        $own = New-RepositoryContext @{ '.github/workflows/ci.yml' = 'on: push'; 'a.sh' = 'true' }
        $entry = $own.Definition.Step | Where-Object Name -EQ $Step
        Mock -ModuleName $Module Install-PinnedTool { throw [System.Net.WebException]::new('offline') }
        (Invoke-LocalCheckStep -Context $own -Step $entry 6> $null).Status | Should-BeString 'SKIP'
        Mock -ModuleName $Module Install-PinnedTool { throw 'checksum mismatch' }
        (Invoke-LocalCheckStep -Context $own -Step $entry 6> $null).Status | Should-BeString 'FAIL'
    }

    It 'belong to the parts that the documentation names' {
        $steps = $Context.Definition.Step
        ($steps | Where-Object { -not $_.Part }).Name |
            Should-BeCollection @(
                'gitleaks', 'Documentation check', 'Documentation coverage', 'Line endings', 'Conventions check',
                'British spelling'
            )
        ($steps | Where-Object Part -EQ 'docs').Name | Should-BeString 'Documentation check tests'
        ($steps | Where-Object Part -EQ 'workflows').Name | Should-BeCollection @('Workflow triggers', 'Workflow form', 'actionlint', 'zizmor', 'Workflow pins')
        ($steps | Where-Object Part -EQ 'powershell').Name | Should-BeString 'PSScriptAnalyzer'
        ($steps | Where-Object Part -EQ 'shell').Name |
            Should-BeCollection @('ShellCheck', 'Shell form', 'Executable bits')
        ($steps | Where-Object Part -EQ 'dockerfiles').Name | Should-BeString 'Dockerfile check'
        ($steps | Where-Object Part -EQ 'pester').Name | Should-BeString 'Pester'
        ($steps | Where-Object Part -EQ 'hooks').Name | Should-BeString 'Git hook tests'
        ($steps | Where-Object Part -EQ 'linux').Name | Should-BeString 'Script tests on Linux'
        @(Get-LocalCheckGeneralStep)[-1].Name | Should-BeString 'Script tests on Linux'
    }

    It 'skip the script tests on Linux without docker, with the reason of the project that allows it' {
        $own = New-RepositoryContext @{} @{ MaySkip = @{ 'Script tests on Linux' = 'this machine has no Docker' } }
        $own.Pester = [pscustomobject]@{ Linux = @('tests/scripts') }
        $entry = $own.Definition.Step | Where-Object Name -EQ 'Script tests on Linux'
        Mock -ModuleName LocalCheckLinux Test-LinuxHost { $false }
        Mock -ModuleName LocalCheckDocker Get-Command { } -ParameterFilter { $Name -eq 'docker' }
        $row = Invoke-LocalCheckStep -Context $own -Step $entry 6> $null
        $row.Status | Should-BeString 'SKIP'
        $row.MaySkip | Should-BeString 'this machine has no Docker'
        $row.Detail | Should-BeString 'docker is not on PATH (allowed: this machine has no Docker)'
    }

    It 'leave out the script tests on Linux where the project says so, without a look for docker' {
        $own = New-RepositoryContext @{} @{ LeaveOut = @{ 'Script tests on Linux' = 'a required check runs them' } }
        $own.Pester = [pscustomobject]@{ Linux = @('tests/scripts') }
        $entry = $own.Definition.Step | Where-Object Name -EQ 'Script tests on Linux'
        Mock -ModuleName LocalCheckLinux Invoke-CommitContainer { throw 'docker was looked for' }
        $row = Invoke-LocalCheckStep -Context $own -Step $entry 6> $null
        $row.Status | Should-BeString 'SKIP'
        $row.MaySkip | Should-BeString 'a required check runs them'
        $row.Detail | Should-BeString 'the project leaves the step out (allowed: a required check runs them)'
    }

    It 'skip the check of a Dockerfile without docker' {
        $own = New-RepositoryContext @{ 'Dockerfile' = 'x' }
        $entry = $own.Definition.Step | Where-Object Name -EQ 'Dockerfile check'
        Mock -ModuleName LocalCheckDocker Get-Command { } -ParameterFilter { $Name -eq 'docker' }
        $row = Invoke-LocalCheckStep -Context $own -Step $entry 6> $null
        $row.Status | Should-BeString 'SKIP'
        $row.Detail | Should-BeString 'docker is not on PATH'
    }
}

Describe 'Find-Bash' {
    It 'does not take a function of the session for the program' {
        $expected = Find-Bash
        function global:git { }
        function global:bash { }
        try
        {
            Find-Bash | Should-BeString $expected
        }
        finally
        {
            Remove-Item -Path Function:git, Function:bash
        }
    }

    # Find-Bash branches on the read-only $IsWindows, so each platform runs its own branch.
    Context 'on Windows' -Skip:(-not $IsWindows) {
        BeforeEach {
            $script:Wsl = Join-Path $TestDrive 'System32/bash.exe'
            Mock -ModuleName LocalCheckSteps Get-Command { [pscustomobject]@{ Source = $script:Wsl } } -ParameterFilter {
                $Name -eq 'bash'
            }
        }

        It 'finds the bash of Git for Windows next to <Git>/cmd/git.exe and not the one of WSL' {
            $bash = Join-Path $TestDrive 'GitCmd/bin/bash.exe'
            $null = New-Item -ItemType File -Path $bash -Force
            $git = Join-Path $TestDrive 'GitCmd/cmd/git.exe'
            Mock -ModuleName LocalCheckSteps Get-Command { [pscustomobject]@{ Source = $git } } -ParameterFilter {
                $Name -eq 'git'
            }
            Find-Bash | Should-BeString (Resolve-Path $bash).Path
        }

        It 'finds it in a folder whose name is a pattern' {
            $folder = (New-Item -ItemType Directory -Force -Path (Join-Path $TestDrive 'Git[1]/bin')).FullName
            [System.IO.File]::WriteAllText((Join-Path $folder 'bash.exe'), '')
            $git = Join-Path $TestDrive 'Git[1]/cmd/git.exe'
            Mock -ModuleName LocalCheckSteps Get-Command { [pscustomobject]@{ Source = $git } } -ParameterFilter {
                $Name -eq 'git'
            }
            Find-Bash | Should-BeString (Resolve-Path -LiteralPath (Join-Path $folder 'bash.exe')).Path
        }

        It 'finds the bash of Git for Windows next to <Git>/mingw64/bin/git.exe' {
            $bash = Join-Path $TestDrive 'GitMingw/bin/bash.exe'
            $null = New-Item -ItemType File -Path $bash -Force
            $git = Join-Path $TestDrive 'GitMingw/mingw64/bin/git.exe'
            Mock -ModuleName LocalCheckSteps Get-Command { [pscustomobject]@{ Source = $git } } -ParameterFilter {
                $Name -eq 'git'
            }
            Find-Bash | Should-BeString (Resolve-Path $bash).Path
        }

        It 'finds none when git has no bash next to it, even with the one of WSL on PATH' {
            $git = Join-Path $TestDrive 'GitBare/cmd/git.exe'
            $null = New-Item -ItemType File -Path $git -Force
            Mock -ModuleName LocalCheckSteps Get-Command { [pscustomobject]@{ Source = $git } } -ParameterFilter {
                $Name -eq 'git'
            }
            Find-Bash | Should-BeNull
        }

        It 'finds none without git' {
            Mock -ModuleName LocalCheckSteps Get-Command { $null } -ParameterFilter { $Name -eq 'git' }
            Find-Bash | Should-BeNull
        }
    }

    Context 'off Windows' -Skip:$IsWindows {
        It 'takes the bash on PATH' {
            Mock -ModuleName LocalCheckSteps Get-Command {
                [pscustomobject]@{ Source = '/usr/bin/bash' }
            } -ParameterFilter {
                $Name -eq 'bash'
            }
            Find-Bash | Should-BeString '/usr/bin/bash'
        }

        It 'finds none without a bash on PATH' {
            Mock -ModuleName LocalCheckSteps Get-Command { $null } -ParameterFilter { $Name -eq 'bash' }
            Find-Bash | Should-BeNull
        }
    }
}
