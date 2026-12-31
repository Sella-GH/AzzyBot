# The one way the scripts run gh: Invoke-Process with the output trimmed, the lookup of the executable and of the repository.
# docs/500-operations/030-local-check.md describes the local check that uses it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ProcessRunner.psm1')

# Long enough for a list of many pages, and short beside every wait that reads again and again
$script:TimeoutSeconds = 120

function Find-Gh
{
    <#
    .SYNOPSIS
    The path of the GitHub CLI, or $null when it is not on PATH.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    $gh = Get-Command gh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($gh) { return $gh.Source }
    return $null
}

function Invoke-Gh
{
    <#
    .SYNOPSIS
    Runs gh in a folder and returns what it wrote and how it ended.
    .DESCRIPTION
    A nonzero exit code is the caller's to judge.
    A gh that cannot be started throws.
    A gh that has not ended after two minutes is killed, and the result is a failure that says so.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with ExitCode, Output and Error, both trimmed, and Lines, the non-empty lines of the output, then of the error.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string[]]$ArgumentList
    )

    $call = @{
        FilePath = 'gh'
        ArgumentList = $ArgumentList
        WorkingDirectory = $Path
        TimeoutSeconds = $script:TimeoutSeconds
    }
    $result = Invoke-Process @call
    if ($result.TimedOut)
    {
        # A part of an answer must never pass for the whole one, whatever the exit code of a killed program is
        $message = "gh did not end within $script:TimeoutSeconds seconds and was stopped"
        return [pscustomobject]@{ ExitCode = -1; Output = ''; Error = $message; Lines = @($message) }
    }

    return [pscustomobject]@{
        ExitCode = $result.ExitCode
        Output = $result.Output.Trim()
        Error = $result.Error.Trim()
        Lines = $result.Lines
    }
}

function Invoke-GhOrThrow
{
    <#
    .SYNOPSIS
    Runs gh in a folder and returns what it wrote to its output, and throws when it ends with an error.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string[]]$ArgumentList
    )

    $result = Invoke-Gh -Path $Path -ArgumentList $ArgumentList
    if ($result.ExitCode -ne 0)
    {
        $message = "gh $($ArgumentList -join ' ') failed (exit code $($result.ExitCode)): $($result.Lines -join ' | ')"
        throw [System.InvalidOperationException]::new($message)
    }

    return $result.Output
}

function Get-GhRepository
{
    <#
    .SYNOPSIS
    The repository as owner/name: the given one, or else the one of the checkout in Path, as gh reads it.
    .DESCRIPTION
    Throws for any other form, because the name becomes a part of an address of the GitHub API.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [AllowEmptyString()]
        [string]$Repository = ''
    )

    if (-not $Repository)
    {
        $view = @('repo', 'view', '--json', 'nameWithOwner', '--jq', '.nameWithOwner')
        $Repository = Invoke-GhOrThrow -Path $Path -ArgumentList $view
    }
    if ($Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\z')
    {
        throw [System.InvalidOperationException]::new("The repository '$Repository' is not of the form owner/name.")
    }

    return $Repository
}

Export-ModuleMember -Function Find-Gh, Invoke-Gh, Invoke-GhOrThrow, Get-GhRepository
