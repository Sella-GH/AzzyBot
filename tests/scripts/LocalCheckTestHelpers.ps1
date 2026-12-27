# The set-up that the Pester tests of the local check share, on top of TestHelpers.ps1. Dot-source it after TestHelpers.ps1 in the BeforeAll of a test file:
#   . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
# It is a file of its own, so that the tests of the other scripts do not depend on the modules of the local check in the import graph.

function script:New-TestProject
{
    <#
    .SYNOPSIS
    The hashtable of a project module with a build, a package that needs it and a slow part that waits for its name.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([hashtable]$Change = @{})

    $project = @{
        Name = 'sample'
        Part = @(
            @{ Name = 'build' }
            @{ Name = 'package'; Needs = 'build' }
            @{ Name = 'slow'; Needs = 'build'; OnRequest = $true }
        )
        Path = @(
            @{ Pattern = 'src/*'; Part = 'build' }
            @{ Pattern = 'src/Package.props'; Part = 'package' }
            @{ Pattern = 'keep.txt' }
        )
        Step = @(
            @{
                Name = 'Build'
                Part = 'build'
                Action = { param($Context, $Log) [pscustomobject]@{ Status = 'PASS'; Detail = "$($Context.Definition.Name) $(Split-Path -Leaf $Log)" } }
            }
            @{ Name = 'Pack'; Part = 'package'; Action = { [pscustomobject]@{ Status = 'PASS'; Detail = '' } } }
            @{ Name = 'Slow'; Part = 'slow'; Action = { [pscustomobject]@{ Status = 'PASS'; Detail = '' } } }
        )
        Trigger = @{ 'ci.yml' = 'push' }
    }
    foreach ($key in $Change.Keys)
    {
        $project[$key] = $Change[$key]
    }

    return $project
}

function script:New-TestDefinition
{
    <#
    .SYNOPSIS
    The definition of the local check, with the test project changed by the given keys.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([hashtable]$Change = @{})

    if (-not (Get-Module -Name LocalCheckDefinition))
    {
        Import-ScriptModule 'LocalCheckDefinition'
    }

    return New-LocalCheckDefinition -InputObject (New-TestProject $Change)
}

function script:New-TestContext
{
    <#
    .SYNOPSIS
    The context that the steps take, with a log folder in $TestDrive.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [pscustomobject]$Definition = (New-TestDefinition),
        [string]$Root = $script:Root,
        [string[]]$Part = @(),
        [string[]]$PesterFolder = @('tests/scripts'),
        [string]$Base = 'main',
        [pscustomobject]$Repeat = $null
    )

    if (-not (Get-Module -Name LocalCheckRun))
    {
        Import-ScriptModule 'LocalCheckRun'
    }

    # With the variable the log folder is not in the storage root of the machine, and no old log there is removed
    $savedRoot = $env:LOCAL_CHECK_ROOT
    $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive 'storage'
    try
    {
        $context = @{
            Definition = $Definition
            Root = $Root
            Base = $Base
            Part = $Part
            PesterFolder = $PesterFolder
            Repeat = $Repeat
        }

        return New-LocalCheckContext @context
    }
    finally
    {
        $env:LOCAL_CHECK_ROOT = $savedRoot
    }
}

function script:New-LogFile
{
    <#
    .SYNOPSIS
    The path of an empty log file in $TestDrive.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $path = Join-Path $TestDrive "$([guid]::NewGuid().ToString('N')).log"
    $null = New-Item -ItemType File -Path $path

    return $path
}
