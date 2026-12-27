# The one way the scripts run git: Invoke-Process with the failure behaviour that the caller chooses.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ProcessRunner.psm1')

function Invoke-Git
{
    <#
    .SYNOPSIS
    Runs git in a directory and returns its output lines, or its result for a caller that judges the exit code.
    .DESCRIPTION
    OnFailure says what a nonzero exit code does.
    Throw, the default, throws with the lines of the output.
    Null returns $null.
    Result returns the object of Invoke-Process with the exit code, whatever it is, instead of the lines.
    The message of Throw adds those of the standard error.
    A git that cannot be started throws in every mode.
    UnquotedPaths sets core.quotepath=false, so that a path with a non-ASCII character is not quoted.
    NoPrompt makes git and the credential manager fail at once instead of asking for a password, and restores the environment afterwards.
    .OUTPUTS
    System.String, the non-empty lines of the standard output, or with -OnFailure Result System.Management.Automation.PSCustomObject with ExitCode, Output, Error and Lines.
    #>
    [OutputType([object[]], [pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string[]]$ArgumentList,

        [ValidateSet('Throw', 'Null', 'Result')]
        [string]$OnFailure = 'Throw',

        [switch]$UnquotedPaths,

        [switch]$NoPrompt
    )

    $arguments = if ($UnquotedPaths) { @('-c', 'core.quotepath=false') + $ArgumentList } else { $ArgumentList }
    $saved = @{ GIT_TERMINAL_PROMPT = $env:GIT_TERMINAL_PROMPT; GCM_INTERACTIVE = $env:GCM_INTERACTIVE }
    if ($NoPrompt)
    {
        $env:GIT_TERMINAL_PROMPT = '0'
        $env:GCM_INTERACTIVE = 'never'
    }
    try
    {
        $result = Invoke-Process -FilePath 'git' -ArgumentList $arguments -WorkingDirectory $Path
    }
    finally
    {
        if ($NoPrompt)
        {
            $env:GIT_TERMINAL_PROMPT = $saved.GIT_TERMINAL_PROMPT
            $env:GCM_INTERACTIVE = $saved.GCM_INTERACTIVE
        }
    }
    if ($OnFailure -eq 'Result')
    {
        return $result
    }
    if ($result.ExitCode -ne 0)
    {
        if ($OnFailure -eq 'Null')
        {
            return $null
        }
        throw "git $($ArgumentList -join ' ') failed (exit code $($result.ExitCode)): $($result.Lines -join ' | ')"
    }

    return @($result.Output -split "`r?`n" | Where-Object { $_ -ne '' })
}

function Get-GitCurrentBranch
{
    <#
    .SYNOPSIS
    The name of the checked-out branch, or an empty string for a detached HEAD.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    return "$(@(Invoke-Git -Path $Path -ArgumentList @('branch', '--show-current') -OnFailure Null) | Select-Object -First 1)"
}

Export-ModuleMember -Function Invoke-Git, Get-GitCurrentBranch
