# The run of the local check: the context that every step takes, the steps of the chosen parts in their order, and the rows of the result table.
# LocalCheckDefinition.psm1 gives the steps, and docs/500-operations/030-local-check.md describes the run.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitStatus.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckPester.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckStorage.psm1')

$script:CleanTreeStep = 'Clean working tree'

# The lines of the log that a failed step prints.
# In CI nobody can open the log afterwards, and the cause often stands far above the end, such as the name of a failed test above its stack trace and the summary.
$script:FailureLines = 30
$script:FailureLinesInCI = 2000

function New-LocalCheckContext
{
    <#
    .SYNOPSIS
    The context that every step of a run takes.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Definition, Root and Base, Part, the parts that run, Step, their steps, and StepName, the name of every row that a complete run has, those of the kept parts included, which the stamp asks for.
    It also has Pester, the plan of Get-LocalCheckPesterPlan, LogDirectory, a log folder of its own, and RunStart.
    Covered has Part and Pester, the parts and folders that ran or kept their result, and Kept lists the kept ones as Get-LocalCheckRepeat returns them.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Definition,

        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Base,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Part,

        [AllowEmptyCollection()]
        [string[]]$PesterFolder = @('tests/scripts'),

        # What Get-LocalCheckRepeat chose of Part and PesterFolder, all of it by default
        [AllowNull()]
        [pscustomobject]$Repeat = $null
    )

    $covered = Get-LocalCheckPesterPlan -Root $Root -Part $Part -Folders $PesterFolder
    $running = $Part
    $plan = $covered
    if ($Repeat)
    {
        $running = $Repeat.Part
        $choice = @{ Folders = $Repeat.Pester; LinuxFolders = $Repeat.Linux }
        $plan = Get-LocalCheckPesterPlan -Root $Root -Part $running @choice
    }
    $steps = @($Definition.Step | Where-Object { -not $_.Part -or $_.Part -in $running })
    $needed = @($Definition.Step | Where-Object { -not $_.Part -or $_.Part -in $Part })

    return [pscustomobject]@{
        Definition = $Definition
        Root = $Root
        Base = $Base
        Part = [string[]]@($running)
        Step = $steps
        StepName = [string[]]@(@(foreach ($step in $needed) { $step.Name }) + $script:CleanTreeStep)
        Pester = $plan
        Covered = [pscustomobject]@{ Part = [string[]]@($Part); Pester = $covered.Ran }
        Kept = @(if ($Repeat) { $Repeat.Kept })
        LogDirectory = New-LocalCheckLogDirectory -Name $Definition.Name
        RunStart = [System.TimeProvider]::System.GetLocalNow()
    }
}

function Select-StepResult
{
    <#
    .SYNOPSIS
    The one result among what the action of a step returned, or a failure when it returned none, several or one with an unknown status.
    .DESCRIPTION
    An object without the property Status is the output of a command that the action did not capture.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$ActionOutput
    )

    $results = @($ActionOutput | Where-Object { $null -ne $_ -and $_.PSObject.Properties['Status'] })
    if ($results.Count -eq 0)
    {
        return New-StepResult -Status FAIL -Detail 'the step returned no result'
    }
    if ($results.Count -gt 1)
    {
        return New-StepResult -Status FAIL -Detail "the step returned $($results.Count) results ($(@(foreach ($result in $results) { $result.Status }) -join ', ')), but an action returns one"
    }
    $status = "$($results[0].Status)".ToUpperInvariant()
    if ($status -notin 'PASS', 'FAIL', 'SKIP')
    {
        return New-StepResult -Status FAIL -Detail "the step returned the unknown status '$($results[0].Status)'"
    }
    $detail = $results[0].PSObject.Properties['Detail']
    $failedFile = $results[0].PSObject.Properties['FailedFile']

    return New-StepResult -Status $status -Detail "$(if ($detail) { $detail.Value })" -FailedFile (
        $failedFile ? $failedFile.Value : $null)
}

function Invoke-LocalCheckStep
{
    <#
    .SYNOPSIS
    Runs one step with its log, prints its result and returns the row of the table.
    .DESCRIPTION
    An exception fails the step, and so does an action that does not return exactly one result.
    A NotSupportedException and a WebException skip it instead: a tool that does not exist for this platform, and a download without a network.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Step, the name of the step, Status, Seconds, Detail, MaySkip and FailedFile.
    MaySkip is the reason of the definition why a skip of the step does not block the push, or an empty text.
    FailedFile names the test files that failed, and is $null when the step cannot say which.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [pscustomobject]$Step
    )

    $log = Join-Path $Context.LogDirectory $Step.LogName
    $null = New-Item -ItemType File -Force -Path $log
    Write-Host "==> $($Step.Name)"
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    try
    {
        $result = New-StepResult -Status FAIL -Detail 'the step left its action with break or continue'
        # A break or continue of the action ends this loop and not the one over the steps
        do
        {
            $output = @(& $Step.Action $Context $log)
            $result = Select-StepResult -ActionOutput $output
        } while ($false)
    }
    catch [System.NotSupportedException], [System.Net.WebException]
    {
        $result = New-StepResult -Status SKIP -Detail $_.Exception.Message
    }
    catch
    {
        # An action is any code of a project, and whatever it throws fails its step alone, so the other steps still run
        $result = New-StepResult -Status FAIL -Detail $_.Exception.Message
    }
    $watch.Stop()

    $detail = $result.Detail
    if ($result.Status -eq 'SKIP' -and $Step.MaySkip)
    {
        $detail = "$detail (allowed: $($Step.MaySkip))"
    }
    Write-Host "    $($result.Status) $detail"
    if ($result.Status -eq 'FAIL')
    {
        Write-Host "    Log: $log"
        $tail = $env:CI ? $script:FailureLinesInCI : $script:FailureLines
        Get-Content -LiteralPath $log -Tail $tail | ForEach-Object { Write-Host "    | $_" }
    }

    return [pscustomobject]@{
        Step = $Step.Name
        Status = $result.Status
        Seconds = [math]::Round($watch.Elapsed.TotalSeconds)
        Detail = $detail
        MaySkip = $Step.MaySkip
        FailedFile = $result.FailedFile
    }
}

function Get-TreeEntry
{
    <#
    .SYNOPSIS
    The changed, staged and untracked files of a repository that .gitignore does not cover.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, the line of git status, and Hash, the SHA-256 of the file, which is empty for a deleted file and a submodule.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    foreach ($entry in Get-GitStatusEntry -WorkingDirectory $Root)
    {
        $file = Join-Path $Root $entry.Path
        [pscustomobject]@{
            Line = "$($entry.Status) $($entry.Path)"
            Hash = [System.IO.File]::Exists($file) ? (Get-FileHash -LiteralPath $file).Hash : ''
        }
    }
}

function Invoke-LocalCheckRun
{
    <#
    .SYNOPSIS
    Runs the steps of the chosen parts in order, also after a failure, from the root of the repository, and returns the rows of the table.
    .DESCRIPTION
    A step without a part always runs.
    The last step fails when the run changed or left a file that git does not ignore.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Step, Status, Seconds, Detail, MaySkip and FailedFile, one for each step and one for the clean working tree.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $rows = [System.Collections.Generic.List[object]]::new()
    Push-Location -LiteralPath $Context.Root
    try
    {
        $before = @(Get-TreeEntry -Root $Context.Root | ForEach-Object { "$($_.Hash) $($_.Line)" })
        Write-Host "Logs: $($Context.LogDirectory)"
        foreach ($step in $Context.Step)
        {
            $rows.Add((Invoke-LocalCheckStep -Context $Context -Step $step))
        }

        $cleanTree = {
            param($Context, $Log)
            $new = @(Get-TreeEntry -Root $Context.Root | Where-Object { "$($_.Hash) $($_.Line)" -cnotin $before })
            if ($new.Count -gt 0)
            {
                Add-Content -LiteralPath $Log -Value $new.Line
                return New-StepResult -Status FAIL -Detail "the run changed or left $($new.Count) file(s). Ignore or remove them"
            }

            return New-StepResult -Status PASS
        }
        $lastStep = [pscustomobject]@{
            Name = $script:CleanTreeStep
            Action = $cleanTree
            MaySkip = ''
            LogName = 'clean-working-tree.log'
        }
        $rows.Add((Invoke-LocalCheckStep -Context $Context -Step $lastStep))
    }
    finally
    {
        Pop-Location
    }

    return $rows.ToArray()
}

function Get-LocalCheckFailure
{
    <#
    .SYNOPSIS
    The rows that fail the run: every one that is neither PASS nor SKIP, and under -Strict every SKIP.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Step, Status, Seconds, Detail and MaySkip, the rows of Row as they came in.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Row,

        [switch]$Strict
    )

    return @($Row | Where-Object { $_.Status -ne 'PASS' -and ($Strict -or $_.Status -ne 'SKIP') })
}

Export-ModuleMember -Function New-LocalCheckContext, Invoke-LocalCheckStep, Invoke-LocalCheckRun, Get-LocalCheckFailure
