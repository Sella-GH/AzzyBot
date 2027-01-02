---
title: The .NET steps of the local check
type: reference
summary: The ready-made steps that restore, build and test a .NET solution in the local check, their parameters, and how a script reads a property of MSBuild.
audience: [agent, human]
covers: [scripts/LocalCheckDotnet.psm1, scripts/DotnetCommand.psm1]
last_reviewed: 2027-01-02
status: current
---

# The .NET steps of the local check

[LocalCheckDotnet.psm1](../../scripts/LocalCheckDotnet.psm1) holds the steps for .NET that [the project module](030-local-check.md#the-project-module) puts into [the local check](030-local-check.md).

## The steps

| Function | Command | Runs after |
|---|---|---|
| `Invoke-DotnetRestoreStep` | `dotnet restore` | Nothing |
| `Invoke-DotnetBuildStep` | `dotnet build` with `--no-restore --no-incremental -warnaserror`. A project that is up to date would hide its warnings, so every project is compiled again. [A file-based app](#a-file-based-app) takes two properties in place of the last switch | The restore |
| `Invoke-DotnetTestStep` | `dotnet test` with `--no-build` and [the hang limit](#the-hang-limit) | The build of the same configuration |

Each one takes the context and the log of the action and these parameters:

| Parameter | Meaning |
|---|---|
| `-Project` | The solution, the project or the file-based app, relative to the root of the repository |
| `-Configuration` | The configuration to build or test, such as `Release`. The restore has none |
| `-HangTimeout` | [The hang limit](#the-hang-limit) of a test run, such as `2m`. The step that runs tests needs it |
| `-Platform` | The value of the MSBuild property `Platform`, such as `x64`. Without it the command names no platform |
| `-Arguments` | More arguments for the command, such as `-warnnotaserror:NU1901` |
| `-OperatingSystem` | `Windows`, `Linux` or `MacOS`, one or several, when the project builds only there |
| `-Environment` | Variables for the command alone. The value `$null` removes one |

<!-- conventions-check: allow link-first-mention - The file can be missing -->
- The command runs in the folder of `-Project`, because `dotnet` looks for `global.json` from there upwards.
- The tests need `Microsoft.Testing.Platform` as the test runner of `global.json`.
- A step is [skipped](030-local-check.md#skipped-steps) when the SDK of `global.json` is not installed, or on another operating system than `-OperatingSystem` names.
- A step that passes names its SDK in the table.

## A file-based app

`dotnet build` refuses `-warnaserror` for a `.cs` file with the error MSB4025.
The build step therefore passes `-p:TreatWarningsAsErrors=true` for the warnings of the compiler and `-p:MSBuildTreatWarningsAsErrors=true` for those of MSBuild, so a warning fails there too.

## The project module for .NET

This is [scripts/LocalCheckProject.psm1](../../scripts/LocalCheckProject.psm1) for one solution with two configurations:

```powershell
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckDotnet.psm1')

# What every .NET step takes
$script:Build = @{ Project = 'Sample.slnx'; Platform = 'x64' }

function Get-LocalCheckProject
{
    <#
    .SYNOPSIS
    The parts, path rules and steps of this repository.
    #>
    [OutputType([hashtable])]
    [CmdletBinding()]
    param()

    return @{
        Name = 'sample'
        Part = @(
            @{ Name = 'build' }
        )
        Path = @(
            @{ Pattern = 'src/*', 'tests/*'; Exclude = 'tests/scripts/*', 'tests/githooks/*'; Part = 'build' }
            @{
                Pattern = @(
                    '*.slnx', '*.props', '*.targets', '*.editorconfig', 'global.json', 'NuGet.config',
                    'BannedSymbols*.txt')
                Part = 'build'
            }
        )
        Step = @(
            @{
                Name = 'Restore'
                Part = 'build'
                Action = {
                    param($Context, $Log)
                    Invoke-DotnetRestoreStep $Context $Log @script:Build
                }
            }
            @{
                Name = 'Build Debug'
                Part = 'build'
                Action = {
                    param($Context, $Log)
                    Invoke-DotnetBuildStep $Context $Log @script:Build -Configuration Debug
                }
            }
            @{
                Name = 'Build Release'
                Part = 'build'
                Action = {
                    param($Context, $Log)
                    Invoke-DotnetBuildStep $Context $Log @script:Build -Configuration Release
                }
            }
            @{
                Name = 'Test Release'
                Part = 'build'
                Action = {
                    param($Context, $Log)
                    Invoke-DotnetTestStep $Context $Log @script:Build -Configuration Release -HangTimeout 2m
                }
            }
        )
    }
}

Export-ModuleMember -Function Get-LocalCheckProject
```

A Windows application takes its parts, paths and steps from one function instead, which the page *The local check of a Windows application* describes.

## The hang limit

A test run in which no test starts or ends for the time of `-HangTimeout` is stopped and fails, because a test that waits for ever would otherwise hold the check for ever.

- Each test project references `Microsoft.Testing.Extensions.HangDump` and `Microsoft.Testing.Extensions.CrashDump`.
  One without them refuses the arguments, and the step fails.
- The limit counts the time in which no test starts or ends, so a long run of short tests passes, and one test that takes longer is stopped even when it works.
  Choose about four times what the slowest test needs, because a slow machine must not end a run that works.
- The run leaves [a dump](https://learn.microsoft.com/en-us/dotnet/core/testing/microsoft-testing-platform-crash-hang-dumps) of the process and the names of the tests that were still running, also after a crash.
  They are in the folder `TestResults` beside the test program, or in `artifacts/test/` when the project uses the artifacts folder.
- Delete the dumps that you have read, because each one takes more than 100 MB, and on macOS several GB.
- On a Mac whose developer mode is off, the dump opens a prompt of the system for Touch ID or the password, because one program then reads the memory of another.
  The run goes on after the answer (2027-01-01).
  Whether it also ends when nobody answers is not tried yet.
- A dump holds the memory of the process and with it the secrets of a test, so it stays on the machine, and no workflow of a public repository uploads it.

## The coverage

Which lines the tests run is measured by a step of its own, `Invoke-CoverageStep`.
Only a project that measures its coverage has this step and the page *The coverage of the local check*, which describes it.

## A property of MSBuild

`Get-MSBuildProperty` of [DotnetCommand.psm1](../../scripts/DotnetCommand.psm1) returns the value that MSBuild evaluates, so no script searches a project file for a version:

```powershell
Get-MSBuildProperty -Project 'src/Sample/Sample.csproj' -Name 'Version' -Configuration 'Release'
```

It throws when `dotnet` fails.
A property that no file sets is an empty text.
