# The set-up that the test files of Invoke-LocalCheck.ps1 share, on top of TestHelpers.ps1. Dot-source it after TestHelpers.ps1 in the BeforeAll of a test file:
#   . (Join-Path $PSScriptRoot 'InvokeLocalCheckTestHelpers.ps1')

# A clone of its own with the scripts of this repository, whose general steps are replaced by the steps Own and Slow of the project
# The step Own runs the script block of Action, or returns Result, and the part of the step Slow waits for its name
function script:New-CheckRepository
{
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Result = 'PASS',
        [string]$MaySkip = '',
        [string]$Action = "[pscustomobject]@{ Status = '$Result'; Detail = '' }"
    )

    $repository = New-RepositoryWithOrigin 'entry'
    $null = New-Item -ItemType Directory -Path (Join-Path $repository 'scripts')
    Get-ChildItem -LiteralPath $script:Scripts -File | Copy-Item -Destination (Join-Path $repository 'scripts')
    Set-RepositoryFile $repository 'scripts/LocalCheckSteps.psm1' 'function Get-LocalCheckGeneralStep { param($Root) }'
    Set-RepositoryFile $repository 'scripts/LocalCheckProject.psm1' @"
function Get-LocalCheckProject
{
    return @{
        Name = 'entry'
        Part = @(@{ Name = 'slow'; OnRequest = `$true })
        Path = @(@{ Pattern = '*' })
        Step = @(
            @{ Name = 'Own'; MaySkip = '$MaySkip'; Action = { $Action } }
            @{ Name = 'Slow'; Part = 'slow'; Action = { [pscustomobject]@{ Status = 'PASS'; Detail = '' } } }
        )
    }
}
"@
    git -C $repository checkout --quiet -b feature
    git -C $repository add --all
    git -C $repository commit --quiet --message check

    return $repository
}

function script:Invoke-Check
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Repository, [string[]]$Argument = @(), [string]$WorkingDirectory = $TestDrive)

    $saved = $env:LOCAL_CHECK_ROOT
    $savedCI = $env:CI
    $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive 'storage'
    # A run in CI keeps no result of an earlier one
    $env:CI = $null
    try
    {
        $run = Invoke-ChildScript (Join-Path $Repository 'scripts/Invoke-LocalCheck.ps1') $Argument $WorkingDirectory
    }
    finally
    {
        $env:LOCAL_CHECK_ROOT = $saved
        $env:CI = $savedCI
    }

    return [pscustomobject]@{ ExitCode = $run.ExitCode; Text = ($run.Line -join "`n") -replace '\x1b\[[0-9;]*m', '' }
}

function script:Test-Pushed
{
    [CmdletBinding()]
    [OutputType([bool])]
    param([string]$Repository)

    return [bool](git -C $Repository ls-remote origin refs/heads/feature)
}
