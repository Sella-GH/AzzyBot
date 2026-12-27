# The step of the local check that runs the tests of the scripts in a Linux container, on a clone of the checked commit.
# docs/500-operations/080-script-tests-on-linux.md describes the container.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckContainer.psm1')

# The exit code of scripts/Invoke-ScriptTest.ps1 for a module or a tool that it cannot download
$script:DownloadFailed = 3

# What bash runs in the clone, with the folders as the third argument
$script:TestCommand = 'exec pwsh -NoProfile -NonInteractive -File scripts/Invoke-ScriptTest.ps1 -Folders "$3" -ThrottleLimit "$2" -OldestPowerShell'

function Read-FailedTestFile
{
    <#
    .SYNOPSIS
    The test files that failed by the output of scripts/Invoke-ScriptTest.ps1 in a log, or $null when its lines do not name as many as its total counts.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Log
    )

    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $failed = -1
    foreach ($line in Get-Content -LiteralPath $Log)
    {
        if ($line -cmatch '^==> (tests/scripts/.+\.Tests\.ps1) failed: ')
        {
            $null = $names.Add($Matches[1])
        }
        elseif ($line -cmatch ' ([0-9]+) of ([0-9]+) test files passed\.\z')
        {
            $failed = [int]$Matches[2] - [int]$Matches[1]
        }
    }
    # A test can print such a line itself, and the numbers then differ
    if ($names.Count -eq 0 -or $names.Count -ne $failed)
    {
        return $null
    }

    return [string[]]@($names)
}

function Invoke-LocalCheckLinuxStep
{
    <#
    .SYNOPSIS
    Runs scripts/Invoke-ScriptTest.ps1 for the Pester folders of the run in a Linux container, and returns the result of the step.
    .DESCRIPTION
    The container clones the commit of HEAD from the Git directory, which is all that it sees of the machine.
    Two volumes keep the downloaded modules and tools between runs.
    Without a folder there is nothing to test, and on Linux the Pester steps of the run were on Linux already, so the step passes.
    Without docker or an answer of its daemon it throws a NotSupportedException, and without a network for the image a WebException.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status, Detail and FailedFile, the test files that failed, or $null when the log does not say which.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    $folders = @($Context.Pester.Linux)
    if ($folders.Count -eq 0)
    {
        return New-StepResult -Status PASS -Detail 'no test'
    }
    if (Test-LinuxHost)
    {
        return New-StepResult -Status PASS -Detail 'the tests of this run ran on Linux already'
    }

    $request = @{
        Root = $Context.Root
        Log = $Log
        ImagePin = 'script-test-image'
        ContainerName = 'local-check-script-test'
        CommandList = $script:TestCommand
        ArgumentList = $folders -join ','
        Volume = @{
            'local-check-script-test-tools' = '/root/.cache/local-check/tools'
            'local-check-script-test-modules' = '/root/.local/share/powershell/Modules'
        }
    }
    $run = Invoke-CommitContainer @request
    $code = $run.ExitCode
    if (-not $run.Pulled)
    {
        return New-StepResult -Status FAIL -Detail "docker pull ended with exit code $code"
    }
    if ($code -eq 0)
    {
        return New-StepResult -Status PASS -Detail "in the image $($run.ImageVersion)"
    }
    $download = @(Get-Content -LiteralPath $Log | Where-Object { $_ -cmatch '^Download failed: ' }) |
        Select-Object -Last 1
    if ($code -eq $script:DownloadFailed -and $download)
    {
        return New-StepResult -Status SKIP -Detail "in the container: $download"
    }

    return New-StepResult -Status FAIL -Detail "exit code $code in the container" -FailedFile (
        Read-FailedTestFile -Log $Log)
}

Export-ModuleMember -Function Invoke-LocalCheckLinuxStep
