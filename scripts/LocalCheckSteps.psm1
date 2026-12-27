# The general steps of the local check: each one takes the context of the run and the path of its log and returns a result of PASS, FAIL or SKIP.
# LocalCheckDefinition.psm1 joins them with the steps of the project, LocalCheckRun.psm1 runs them, and docs/500-operations/030-local-check.md#the-general-steps describes each one.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitBase.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitOrigin.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckActionlint.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckDockerfile.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckLineEnding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckLinux.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckPester.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTools.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowForm.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowTrigger.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckZizmor.psm1')
Import-Module (Join-Path $PSScriptRoot 'PinnedModule.psm1')
Import-Module (Join-Path $PSScriptRoot 'WorkflowPin.psm1')

# A step runs from the root of the repository and names the script of a check as a plain path or in Path.Combine.
# With Join-Path the test graph would run the tests of the local check for each change to one of these scripts.

function Invoke-GitleaksStep
{
    <#
    .SYNOPSIS
    gitleaks over the whole history of HEAD, with every value redacted in the log.
    .DESCRIPTION
    A shallow clone fails, because the commits that it lacks could hold a secret.
    The rules are those of the file that the project names, else of .gitleaks.toml, else the default ones of gitleaks.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    if ((Invoke-Git -Path $Context.Root -ArgumentList @('rev-parse', '--is-shallow-repository')) -eq 'true')
    {
        return New-StepResult -Status FAIL -Detail 'the clone is shallow, so a part of the history is missing: git fetch --unshallow'
    }
    $gitleaks = Install-PinnedTool -Name gitleaks
    $configuration = $Context.Definition.GitleaksConfiguration
    if (-not $configuration -and (Test-Path -LiteralPath (Join-Path $Context.Root '.gitleaks.toml') -PathType Leaf))
    {
        $configuration = '.gitleaks.toml'
    }
    $arguments = [System.Collections.Generic.List[string]]::new(
        [string[]]@('git', '.', '--log-opts=--full-history HEAD', '--redact=100', '--no-banner'))
    if ($configuration)
    {
        $arguments.Add('--config')
        $arguments.Add($configuration)
    }
    # gitleaks also reads its rules from these variables
    $code = Invoke-Logged $Log $gitleaks $arguments -Environment @{
        GITLEAKS_CONFIG = $null
        GITLEAKS_CONFIG_TOML = $null
    }
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail 'findings in the log, redacted'
    }

    return New-StepResult -Status PASS
}

function Invoke-DocsCheckStep
{
    <#
    .SYNOPSIS
    The documentation check of scripts/Test-Documentation.ps1, with its notices in the report, because nobody opens the log of a step that passed.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $code = Invoke-Logged $Log (Get-PowerShellPath) @(
        '-NoProfile', '-NonInteractive', '-File', 'scripts/Test-Documentation.ps1', '-Root', $Context.Root)
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail 'findings in the log'
    }
    # A notice is "<path>:<line>: [<rule>] notice: <message>"
    $notices = @(Get-Content -LiteralPath $Log | Where-Object { $_ -cmatch ':[0-9]+: \[[a-z-]+\] notice: ' })
    if ($notices.Count -gt 0)
    {
        foreach ($notice in $notices)
        {
            Write-Host "    | $notice"
        }
        return New-StepResult -Status PASS -Detail "$($notices.Count) page(s) to split soon"
    }

    return New-StepResult -Status PASS
}

function Invoke-DocsCoverageStep
{
    <#
    .SYNOPSIS
    scripts/Test-DocumentationCoverage.ps1 before the pull request has a text: the documents that the change should review.
    .DESCRIPTION
    A line of the pull request text can waive a finding, so the findings do not fail the run.
    The check of the pull request text fails for those that stay.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $base = Resolve-GitBase -Path $Context.Root -Base $Context.Base
    if (-not $base.Found)
    {
        return New-StepResult -Status SKIP -Detail "$($base.Ref) not found, so the changed files are unknown"
    }
    $code = Invoke-Logged $Log (Get-PowerShellPath) @(
        '-NoProfile', '-NonInteractive', '-File', 'scripts/Test-DocumentationCoverage.ps1', '--root', $Context.Root,
        '--base', $base.Ref, '--pending')
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail "exit code $code"
    }
    # A finding is "<check>: <where>: <message>", and the last line counts them
    $findings = @(Get-Content -LiteralPath $Log | Where-Object { $_ -match '^documentation-coverage-check: \S.*: ' })
    if ($findings.Count -gt 0)
    {
        foreach ($finding in $findings)
        {
            Write-Host "    | $finding"
        }
        return New-StepResult -Status PASS -Detail "$($findings.Count) to settle before the merge: review the document or give the reason in the pull request"
    }

    return New-StepResult -Status PASS
}

function Invoke-WorkflowTriggersStep
{
    <#
    .SYNOPSIS
    Fails when a workflow starts on an event that the project module does not give it.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $files = @(Get-WorkflowFile -Root $Context.Root)
    $problems = @(Get-WorkflowTriggerProblem -WorkflowFiles $files -Allowed $Context.Definition.Trigger)
    $problems | Add-Content -LiteralPath $Log
    if ($problems.Count -gt 0)
    {
        return New-StepResult -Status FAIL -Detail ($problems -join ', ')
    }

    return New-StepResult -Status PASS -Detail "$($files.Count) workflows"
}

function Invoke-WorkflowFormStep
{
    <#
    .SYNOPSIS
    Fails when a tracked or new workflow or action of the repository breaks a rule of the workflow form.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $listing = @('ls-files', '--cached', '--others', '--exclude-standard', '.github/workflows/*', '.github/actions/*')
    $files = @(Invoke-Git -Path $Context.Root -ArgumentList $listing -UnquotedPaths |
            Where-Object {
                $_ -cmatch '^\.github/(?:workflows/[^/]+|actions/(?:.+/)?action)\.ya?ml\z' -and
                (Test-Path -LiteralPath (Join-Path $Context.Root $_))
            } | Sort-Object -Culture 'en-US' -CaseSensitive -Unique)
    $source = @{
        Root = $Context.Root
        Paths = $files
        Repository = Get-OriginRepository -Root $Context.Root
        Publish = $Context.Definition.Publish
    }
    $problems = @(Get-WorkflowFormProblem @source)
    $problems | Add-Content -LiteralPath $Log
    if ($problems.Count -gt 0)
    {
        return New-StepResult -Status FAIL -Detail "$($problems.Count) findings in the log"
    }

    return New-StepResult -Status PASS -Detail "$($files.Count) files"
}

function Invoke-WorkflowPinStep
{
    <#
    .SYNOPSIS
    Fails when a pin that the change brings has a wrong version or a known vulnerability.
    .DESCRIPTION
    Only a changed pin asks GitHub, so every other run needs neither the network nor a login.
    Without an answer the step fails and is not skipped.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $base = Resolve-GitBase -Path $Context.Root -Base $Context.Base
    if (-not $base.Found)
    {
        return New-StepResult -Status SKIP -Detail "$($base.Ref) not found, so the changed pins are unknown"
    }
    $start = Invoke-Git -Path $Context.Root -ArgumentList @('merge-base', $base.Ref, 'HEAD') | Select-Object -First 1
    $comparison = @{
        WorkflowPin = @(Get-WorkflowPin -Root $Context.Root)
        KnownPin = @(Get-WorkflowPin -Root $Context.Root -Commit $start)
    }
    $changed = @(Select-ChangedWorkflowPin @comparison)
    if ($changed.Count -eq 0)
    {
        return New-StepResult -Status PASS -Detail 'no changed pin'
    }
    $accepted = (Get-CheckConfiguration -Root $Context.Root).WorkflowPins.Advisories
    $problems = @(Get-WorkflowPinProblem -Root $Context.Root -WorkflowPin $changed -Accepted $accepted)
    $problems | Add-Content -LiteralPath $Log
    if ($problems.Count -gt 0)
    {
        return New-StepResult -Status FAIL -Detail "$($problems.Count) findings in the log"
    }

    return New-StepResult -Status PASS -Detail "$($changed.Count) changed pins"
}

function Invoke-LineEndingStep
{
    <#
    .SYNOPSIS
    Fails when a tracked file has other line endings than .gitattributes gives it.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $problems = @(Get-LineEndingProblem -Root $Context.Root)
    $problems | Add-Content -LiteralPath $Log
    if ($problems.Count -gt 0)
    {
        return New-StepResult -Status FAIL -Detail "$($problems.Count) files in the log"
    }

    return New-StepResult -Status PASS
}

function Invoke-ConventionsStep
{
    <#
    .SYNOPSIS
    scripts/Test-Conventions.ps1 over the lines that the branch changed against the base.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $base = Resolve-GitBase -Path $Context.Root -Base $Context.Base
    if (-not $base.Found)
    {
        return New-StepResult -Status SKIP -Detail "$($base.Ref) not found, so the changed lines are unknown"
    }
    $code = Invoke-Logged $Log (Get-PowerShellPath) @(
        '-NoProfile', '-NonInteractive', '-File', 'scripts/Test-Conventions.ps1', '-Path', $Context.Root,
        '-Base', $base.Ref)
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail 'findings in the log'
    }

    return New-StepResult -Status PASS
}

function Invoke-BritishSpellingStep
{
    <#
    .SYNOPSIS
    scripts/Test-BritishSpelling.ps1 over the files that the branch changed against the base.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $base = Resolve-GitBase -Path $Context.Root -Base $Context.Base
    if (-not $base.Found)
    {
        return New-StepResult -Status SKIP -Detail "$($base.Ref) not found, so the changed files are unknown"
    }
    $code = Invoke-Logged $Log (Get-PowerShellPath) @(
        '-NoProfile', '-NonInteractive', '-File', 'scripts/Test-BritishSpelling.ps1', '-Path', $Context.Root,
        '-Base', $base.Ref)
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail 'findings in the log'
    }

    return New-StepResult -Status PASS
}

function Invoke-ScriptAnalyzerStep
{
    <#
    .SYNOPSIS
    scripts/Test-PowerShell.ps1 with the pinned PSScriptAnalyzer, over the files that differ from the base.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    # The script installs the module as well, but only here a failed install becomes a skip
    Install-PinnedModule -Name PSScriptAnalyzer
    # With a base that is not found the script analyses every file, so this step never skips for it
    $base = Resolve-GitBase -Path $Context.Root -Base $Context.Base
    $code = Invoke-Logged $Log (Get-PowerShellPath) @(
        '-NoProfile', '-NonInteractive', '-File', 'scripts/Test-PowerShell.ps1', '-Path', $Context.Root,
        '-Base', $base.Ref)
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail 'findings in the log'
    }

    return New-StepResult -Status PASS -Detail "PSScriptAnalyzer $(Get-PinnedModuleVersion -Name PSScriptAnalyzer)"
}

function Invoke-ShellCheckStep
{
    <#
    .SYNOPSIS
    ShellCheck with all its optional checks over the shell scripts: every tracked or untracked, not ignored *.sh file and every file of .githooks/.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $listing = @('ls-files', '--cached', '--others', '--exclude-standard', '*.sh', '.githooks/*')
    $files = @(Invoke-Git -Path $Context.Root -ArgumentList $listing -UnquotedPaths |
            Where-Object { Test-Path -LiteralPath (Join-Path $Context.Root $_) } |
            Sort-Object -Culture 'en-US' -CaseSensitive -Unique)
    if ($files.Count -eq 0)
    {
        return New-StepResult -Status PASS -Detail 'no script'
    }
    $shellcheck = Install-PinnedTool -Name shellcheck
    # Without --norc a .shellcheckrc in the home folder would change the result, and the options of SHELLCHECK_OPTS could hide findings
    $arguments = @('--norc', '--enable=all', '--external-sources', '--source-path=SCRIPTDIR', '--format=gcc') + $files
    $code = Invoke-Logged $Log $shellcheck $arguments -Environment @{ SHELLCHECK_OPTS = $null }
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail 'findings in the log'
    }

    return New-StepResult -Status PASS -Detail "$($files.Count) scripts"
}

function Invoke-ShellFormStep
{
    <#
    .SYNOPSIS
    scripts/Test-Shell.ps1 with the pinned shfmt, over every shell script.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    # The script installs the tool as well, but only here a failed download becomes a skip
    $null = Install-PinnedTool -Name shfmt
    $code = Invoke-Logged $Log (Get-PowerShellPath) @(
        '-NoProfile', '-NonInteractive', '-File', 'scripts/Test-Shell.ps1', '-Path', $Context.Root)
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail 'findings in the log'
    }

    return New-StepResult -Status PASS -Detail "shfmt $((Get-ToolPin -Name shfmt).version)"
}

function Invoke-ExecutableBitStep
{
    <#
    .SYNOPSIS
    Fails when a tracked shell script or Git hook has not its mode in the index.
    .DESCRIPTION
    A file whose name ends with -common.sh is only sourced by other scripts and has the mode 100644, and every other one has 100755.
    The index gives the same answer on Windows, where a file has no executable bit.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $listing = @('ls-files', '--stage', '--', '*.sh', '.githooks/*')
    $entries = @(Invoke-Git -Path $Context.Root -ArgumentList $listing -UnquotedPaths)
    $missing = [System.Collections.Generic.List[string]]::new()
    $surplus = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in $entries)
    {
        $head, $path = $entry -split "`t", 2
        if ($path -cmatch '-common\.sh\z')
        {
            if ($head -cnotmatch '^100644 ') { $surplus.Add($path) }
        }
        elseif ($head -cnotmatch '^100755 ') { $missing.Add($path) }
    }
    @(
        foreach ($path in $missing) { "$path is not executable. Run: git update-index --chmod=+x $path" }
        foreach ($path in $surplus)
        {
            "$path is only sourced and must not be executable. Run: git update-index --chmod=-x $path"
        }
    ) | Add-Content -LiteralPath $Log
    if ($missing.Count -gt 0 -or $surplus.Count -gt 0)
    {
        $detail = @(
            if ($missing.Count -gt 0) { "not executable in the index: $($missing -join ', ')" }
            if ($surplus.Count -gt 0) { "executable in the index: $($surplus -join ', ')" }
        ) -join '. '
        return New-StepResult -Status FAIL -Detail $detail
    }

    return New-StepResult -Status PASS -Detail "$($entries.Count) scripts"
}

function Find-Bash
{
    <#
    .SYNOPSIS
    The path of a bash that runs the shell tests: the bash of Git for Windows on Windows (not the one of WSL), bash on PATH elsewhere, else $null.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    if ($IsWindows)
    {
        $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($git)
        {
            # git.exe lives in <Git>\cmd or <Git>\mingw64\bin, and the bash is <Git>\bin\bash.exe.
            $directory = Split-Path -Parent $git.Source
            foreach ($candidate in @((Join-Path $directory '../bin/bash.exe'), (Join-Path $directory '../../bin/bash.exe')))
            {
                if (Test-Path -LiteralPath $candidate)
                {
                    return (Resolve-Path -LiteralPath $candidate).Path
                }
            }
        }
        return $null
    }
    $bash = Get-Command bash -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($bash)
    {
        return $bash.Source
    }
    return $null
}

function Invoke-GitHookTestsStep
{
    <#
    .SYNOPSIS
    tests/githooks/test.sh, which runs the hooks of .githooks/ in temporary repositories.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Context', Justification = 'Every step takes the context of the run, though this one does not need it (2026-12-23).')]
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $bash = Find-Bash
    if (-not $bash)
    {
        return New-StepResult -Status SKIP -Detail 'bash not found'
    }
    $code = Invoke-Logged $Log $bash @('tests/githooks/test.sh')
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail 'a test failed'
    }

    return New-StepResult -Status PASS
}

function Get-LocalCheckGeneralStep
{
    <#
    .SYNOPSIS
    The general steps in the order of a run, in the form in which a project module gives its own.
    .DESCRIPTION
    A step without a part always runs.
    #>
    [OutputType([hashtable])]
    [CmdletBinding()]
    param()

    @{ Name = 'gitleaks'; Action = { param($Context, $Log) Invoke-GitleaksStep $Context $Log } }
    @{ Name = 'Documentation check'; Action = { param($Context, $Log) Invoke-DocsCheckStep $Context $Log } }
    @{ Name = 'Documentation coverage'; Action = { param($Context, $Log) Invoke-DocsCoverageStep $Context $Log } }
    @{
        Name = 'Documentation check tests'
        Part = 'docs'
        Action = { param($Context, $Log) Invoke-LocalCheckPester $Context $Log $Context.Pester.Docs }
    }
    @{
        Name = 'Workflow triggers'
        Part = 'workflows'
        Action = { param($Context, $Log) Invoke-WorkflowTriggersStep $Context $Log }
    }
    @{
        Name = 'Workflow form'
        Part = 'workflows'
        Action = { param($Context, $Log) Invoke-WorkflowFormStep $Context $Log }
    }
    @{ Name = 'actionlint'; Part = 'workflows'; Action = { param($Context, $Log) Invoke-ActionlintStep $Context $Log } }
    @{ Name = 'zizmor'; Part = 'workflows'; Action = { param($Context, $Log) Invoke-ZizmorStep $Context $Log } }
    @{ Name = 'Workflow pins'; Part = 'workflows'; Action = { param($Context, $Log) Invoke-WorkflowPinStep $Context $Log } }
    @{ Name = 'Line endings'; Action = { param($Context, $Log) Invoke-LineEndingStep $Context $Log } }
    @{ Name = 'Conventions check'; Action = { param($Context, $Log) Invoke-ConventionsStep $Context $Log } }
    @{ Name = 'British spelling'; Action = { param($Context, $Log) Invoke-BritishSpellingStep $Context $Log } }
    @{
        Name = 'PSScriptAnalyzer'
        Part = 'powershell'
        Action = { param($Context, $Log) Invoke-ScriptAnalyzerStep $Context $Log }
    }
    @{ Name = 'ShellCheck'; Part = 'shell'; Action = { param($Context, $Log) Invoke-ShellCheckStep $Context $Log } }
    @{ Name = 'Shell form'; Part = 'shell'; Action = { param($Context, $Log) Invoke-ShellFormStep $Context $Log } }
    @{ Name = 'Executable bits'; Part = 'shell'; Action = { param($Context, $Log) Invoke-ExecutableBitStep $Context $Log } }
    @{
        Name = 'Dockerfile check'
        Part = 'dockerfiles'
        Action = { param($Context, $Log) Invoke-DockerfileStep $Context $Log }
    }
    @{
        Name = 'Pester'
        Part = 'pester'
        Action = {
            param($Context, $Log)
            Invoke-LocalCheckPester $Context $Log $Context.Pester.Pester $Context.Pester.Exclude
        }
    }
    @{ Name = 'Git hook tests'; Part = 'hooks'; Action = { param($Context, $Log) Invoke-GitHookTestsStep $Context $Log } }
    @{
        Name = 'Script tests on Linux'
        Part = 'linux'
        Action = { param($Context, $Log) Invoke-LocalCheckLinuxStep $Context $Log }
    }
}

Export-ModuleMember -Function Find-Bash, Get-LocalCheckGeneralStep, Invoke-GitleaksStep, Invoke-DocsCheckStep,
Invoke-DocsCoverageStep, Invoke-WorkflowTriggersStep, Invoke-WorkflowFormStep, Invoke-WorkflowPinStep,
Invoke-LineEndingStep, Invoke-ConventionsStep, Invoke-BritishSpellingStep, Invoke-ScriptAnalyzerStep,
Invoke-ShellCheckStep, Invoke-ShellFormStep, Invoke-ExecutableBitStep, Invoke-GitHookTestsStep
