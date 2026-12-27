# The .NET steps of the local check: restore, build and test of a solution, a project or a file-based app, with the SDK that its global.json asks for.
# scripts/LocalCheckProject.psm1 of the project calls them, and docs/500-operations/040-dotnet-local-check.md describes them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'ProcessRunner.psm1')

function Get-RequestedSdkVersion
{
    <#
    .SYNOPSIS
    The SDK version of the global.json that holds for a folder, or $null when no file names one.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    # dotnet takes the first global.json from the folder upwards
    for ($folder = [System.IO.DirectoryInfo]::new($Path); $null -ne $folder; $folder = $folder.Parent)
    {
        $file = Join-Path $folder.FullName 'global.json'
        if (Test-Path -LiteralPath $file -PathType Leaf)
        {
            $settings = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -AsHashtable
            return $settings['sdk']?['version']
        }
    }

    return $null
}

function Get-DotnetSdkVersion
{
    <#
    .SYNOPSIS
    The version of the .NET SDK that dotnet takes in a folder.
    .DESCRIPTION
    Throws a NotSupportedException when dotnet or the SDK of global.json is not installed, which skips the step that asks.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Get-Command -Name 'dotnet' -CommandType Application -ErrorAction Ignore))
    {
        throw [System.NotSupportedException]::new('the .NET SDK is not installed')
    }
    # A method of .NET and a child process do not know the current location of PowerShell
    $Path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    # dotnet --version fails where global.json asks for an SDK that is not installed
    $result = Invoke-Process -FilePath 'dotnet' -ArgumentList '--version' -WorkingDirectory $Path
    if ($result.ExitCode -ne 0)
    {
        $version = Get-RequestedSdkVersion -Path $Path
        throw [System.NotSupportedException]::new("the .NET SDK $(if ($version) { "$version of global.json " })is not installed")
    }

    return $result.Output.Trim()
}

function Assert-OperatingSystem
{
    <#
    .SYNOPSIS
    Throws a NotSupportedException, which skips the step, when this machine runs none of the given operating systems.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [string[]]$OperatingSystem = @()
    )

    $current = $IsWindows ? 'Windows' : ($IsMacOS ? 'MacOS' : 'Linux')
    if ($OperatingSystem.Count -gt 0 -and $current -notin $OperatingSystem)
    {
        throw [System.NotSupportedException]::new("it builds on $($OperatingSystem -join ' and ') only")
    }
}

function Invoke-DotnetStep
{
    <#
    .SYNOPSIS
    A step that is one dotnet command on a solution, a project or a file-based app: PASS with exit code 0, FAIL with any other, SKIP without its SDK or on another operating system.
    .DESCRIPTION
    Project is relative to the root of the repository.
    The command runs in the folder of Project, because dotnet looks for global.json, which names the SDK and the test runner, from the current folder upwards.
    So an argument names Project by its file name alone.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log,

        [Parameter(Mandatory)]
        [string]$Project,

        [Parameter(Mandatory)]
        [string[]]$Arguments,

        [ValidateSet('Windows', 'Linux', 'MacOS')]
        [string[]]$OperatingSystem = @(),

        [System.Collections.IDictionary]$Environment = @{}
    )

    Assert-OperatingSystem -OperatingSystem $OperatingSystem
    $path = Join-Path $Context.Root $Project
    if (-not (Test-Path -LiteralPath $path -PathType Leaf))
    {
        return New-StepResult -Status FAIL -Detail "$Project does not exist"
    }

    $folder = Split-Path -Parent $path
    $sdk = Get-DotnetSdkVersion -Path $folder
    Push-Location -LiteralPath $folder
    try
    {
        $code = Invoke-Logged -Log $Log -FilePath 'dotnet' -Arguments $Arguments -Environment $Environment
    }
    finally
    {
        Pop-Location
    }
    if ($code -ne 0)
    {
        return New-StepResult -Status FAIL -Detail "exit code $code"
    }

    return New-StepResult -Status PASS -Detail ".NET SDK $sdk"
}

function Get-PlatformArgument
{
    <#
    .SYNOPSIS
    The argument that builds for a platform, or none.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [string]$Platform
    )

    return [string[]]@(if ($Platform) { "-p:Platform=$Platform" })
}

function Get-DotnetTestArgument
{
    <#
    .SYNOPSIS
    The arguments that test the build of a configuration without a new build.
    .DESCRIPTION
    A run in which nothing happens for HangTimeout, such as 2m, ends and names the tests that hang, and it leaves a dump, as a crash does.
    Each test project needs the packages Microsoft.Testing.Extensions.HangDump and Microsoft.Testing.Extensions.CrashDump.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Project,

        [Parameter(Mandatory)]
        [string]$Configuration,

        [Parameter(Mandatory)]
        [string]$HangTimeout,

        [string]$Platform
    )

    $kind = [System.IO.Path]::GetExtension($Project) -in '.sln', '.slnx', '.slnf' ? '--solution' : '--project'

    return [string[]]@(@('test', $kind, (Split-Path -Leaf $Project), '-c', $Configuration) +
        (Get-PlatformArgument -Platform $Platform) +
        @('--no-build', '--hangdump', '--hangdump-timeout', $HangTimeout, '--crashdump'))
}

function Invoke-DotnetRestoreStep
{
    <#
    .SYNOPSIS
    Restores the packages, which the build and test steps after it do not repeat.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log,

        [Parameter(Mandatory)]
        [string]$Project,

        [string]$Platform,

        [AllowEmptyCollection()]
        [string[]]$Arguments = @(),

        [ValidateSet('Windows', 'Linux', 'MacOS')]
        [string[]]$OperatingSystem = @(),

        [System.Collections.IDictionary]$Environment = @{}
    )

    $dotnetArguments = @('restore', (Split-Path -Leaf $Project)) +
    @(Get-PlatformArgument -Platform $Platform) + $Arguments

    $request = @{
        Context = $Context
        Log = $Log
        Project = $Project
        Arguments = $dotnetArguments
        OperatingSystem = $OperatingSystem
        Environment = $Environment
    }
    return Invoke-DotnetStep @request
}

function Invoke-DotnetBuildStep
{
    <#
    .SYNOPSIS
    Builds one configuration after the step that restores, and fails on every warning.
    .DESCRIPTION
    A project that an earlier build compiled is up to date for MSBuild and hides its warnings, so every project is compiled again.
    A file-based app takes the two properties behind -warnaserror, because dotnet build refuses the switch itself for a .cs file with MSB4025.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log,

        [Parameter(Mandatory)]
        [string]$Project,

        [Parameter(Mandatory)]
        [string]$Configuration,

        [string]$Platform,

        [AllowEmptyCollection()]
        [string[]]$Arguments = @(),

        [ValidateSet('Windows', 'Linux', 'MacOS')]
        [string[]]$OperatingSystem = @(),

        [System.Collections.IDictionary]$Environment = @{}
    )

    $warningArguments = if ([System.IO.Path]::GetExtension($Project) -eq '.cs')
    {
        '-p:TreatWarningsAsErrors=true', '-p:MSBuildTreatWarningsAsErrors=true'
    }
    else { '-warnaserror' }
    $dotnetArguments = @('build', (Split-Path -Leaf $Project), '-c', $Configuration) +
    @(Get-PlatformArgument -Platform $Platform) + @('--no-restore', '--no-incremental') + $warningArguments + $Arguments

    $request = @{
        Context = $Context
        Log = $Log
        Project = $Project
        Arguments = $dotnetArguments
        OperatingSystem = $OperatingSystem
        Environment = $Environment
    }
    return Invoke-DotnetStep @request
}

function Invoke-DotnetTestStep
{
    <#
    .SYNOPSIS
    Runs the tests of one configuration after the step that builds it.
    .DESCRIPTION
    global.json has to name Microsoft.Testing.Platform as the test runner, and HangTimeout goes to Get-DotnetTestArgument.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log,

        [Parameter(Mandatory)]
        [string]$Project,

        [Parameter(Mandatory)]
        [string]$Configuration,

        [Parameter(Mandatory)]
        [string]$HangTimeout,

        [string]$Platform,

        [AllowEmptyCollection()]
        [string[]]$Arguments = @(),

        [ValidateSet('Windows', 'Linux', 'MacOS')]
        [string[]]$OperatingSystem = @(),

        [System.Collections.IDictionary]$Environment = @{}
    )

    $test = @{ Project = $Project; Configuration = $Configuration; Platform = $Platform; HangTimeout = $HangTimeout }
    $dotnetArguments = @(Get-DotnetTestArgument @test) +
    $Arguments

    $request = @{
        Context = $Context
        Log = $Log
        Project = $Project
        Arguments = $dotnetArguments
        OperatingSystem = $OperatingSystem
        Environment = $Environment
    }
    return Invoke-DotnetStep @request
}

Export-ModuleMember -Function Get-DotnetSdkVersion, Get-DotnetTestArgument, Invoke-DotnetStep, Invoke-DotnetRestoreStep,
Invoke-DotnetBuildStep, Invoke-DotnetTestStep
