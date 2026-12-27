# What every step of the local check shares: its result, and a native command that writes to the log of the step.
# docs/500-operations/030-local-check.md describes the local check.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

function New-StepResult
{
    <#
    .SYNOPSIS
    The result of a step for the table of the run.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status, which is PASS, FAIL or SKIP, Detail, and FailedFile, the test files that failed, or $null when the step cannot say which.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('PASS', 'FAIL', 'SKIP')]
        [string]$Status,

        [string]$Detail = '',

        [AllowNull()]
        [string[]]$FailedFile = $null
    )

    return [pscustomobject]@{ Status = $Status; Detail = $Detail; FailedFile = $FailedFile }
}

function Invoke-Logged
{
    <#
    .SYNOPSIS
    Runs a native command with its output appended to a log and returns its exit code.
    .DESCRIPTION
    Environment holds variables for the command alone. The value $null removes a variable, so that a setting of the machine cannot change the result.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Log,

        [Parameter(Mandatory)]
        [string]$FilePath,

        [AllowEmptyCollection()]
        [string[]]$Arguments = @(),

        [System.Collections.IDictionary]$Environment = @{}
    )

    # A failed program is the result that the caller judges
    $PSNativeCommandUseErrorActionPreference = $false
    $saved = @{}
    foreach ($name in $Environment.Keys)
    {
        $saved[$name] = [System.Environment]::GetEnvironmentVariable($name)
    }
    try
    {
        foreach ($name in $Environment.Keys)
        {
            # [System.Environment]::SetEnvironmentVariable would get "" for $null and keep an empty variable
            Set-Item -LiteralPath "Env:$name" -Value $Environment[$name]
        }
        "> $FilePath $($Arguments -join ' ')" | Add-Content -LiteralPath $Log
        # A redirection has no literal form and reads its file as a pattern
        & $FilePath @Arguments *>> ([System.Management.Automation.WildcardPattern]::Escape($Log))
        return $LASTEXITCODE
    }
    finally
    {
        foreach ($name in $saved.Keys)
        {
            Set-Item -LiteralPath "Env:$name" -Value $saved[$name]
        }
    }
}

function Invoke-CommandStep
{
    <#
    .SYNOPSIS
    A step that is one native command: PASS with exit code 0, FAIL with any other.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Log,

        [Parameter(Mandatory)]
        [string]$FilePath,

        [AllowEmptyCollection()]
        [string[]]$Arguments = @(),

        [System.Collections.IDictionary]$Environment = @{}
    )

    $code = Invoke-Logged -Log $Log -FilePath $FilePath -Arguments $Arguments -Environment $Environment
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail "exit code $code"
    }

    return New-StepResult -Status PASS
}

function Get-PowerShellPath
{
    <#
    .SYNOPSIS
    The pwsh that runs the local check, for the steps that start a child PowerShell.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    return [System.Environment]::ProcessPath
}

function Write-LocalCheckRefusal
{
    <#
    .SYNOPSIS
    Prints in red why -Push or -PostStatus did not do its work and returns the exit code 1.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Message
    )

    Write-Host $Message -ForegroundColor Red
    return 1
}

Export-ModuleMember -Function Write-LocalCheckRefusal, New-StepResult, Invoke-Logged, Invoke-CommandStep,
Get-PowerShellPath
