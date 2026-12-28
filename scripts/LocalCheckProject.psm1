# What the local check runs for this repository besides the general parts and steps.
# docs/500-operations/030-local-check.md#the-project-module describes the keys.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCodeQL.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckDotnet.psm1')

# What every .NET step takes
$script:Build = @{ Project = 'AzzyBot.slnx' }
# NU1900 says that nuget.org gave no list of known weaknesses. It says nothing about the code, so it stays a warning.
$script:Allowed = @{ Arguments = '-warnnotaserror:NU1900' }
# dotnet ef reads the build of the step before, so it compiles nothing.
$script:PendingModelChanges = @(
    'ef', 'migrations', 'has-pending-model-changes', '--project', 'src/AzzyBot.Data', '--startup-project', 'src/AzzyBot.Bot',
    '--configuration', 'Release', '--no-build'
)

function Get-LocalCheckProject
{
    <#
    .SYNOPSIS
    The parts, path rules, steps and workflow triggers of this repository.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Context', Justification = 'Every action takes the context of the run, though some do not need it (2026-12-27).')]
    [OutputType([hashtable])]
    [CmdletBinding()]
    param()

    return @{
        Name = 'AzzyBot'

        Part = @(
            @{ Name = 'build' }
            # CodeQL takes long, and the workflow codeql.yml runs it every week
            @{ Name = 'codeql'; OnRequest = $true }
        )

        Path = @(
            # The settings of the tools and of a build can change the result of any step
            @{
                Pattern = @('*.editorconfig', 'BannedSymbols*.txt', 'Shared.*.props', 'Shared.*.targets')
                Part = 'all'
            }
            @{
                Pattern = @(
                    'src/*', 'tests/AzzyBot.*', 'tests/CodeRules.Analyzers.Tests/*', '.config/dotnet-tools.json',
                    '*.slnx', '*.props', '*.targets', 'global.json', 'Nuget.config'
                )
                Part = 'build'
            }
            @{ Pattern = 'docker-compose*.yml' }
            @{ Pattern = 'LICENSE', 'legal/*' }
        )

        Step = @(
            @{
                Name = 'Restore'
                Part = 'build'
                Action = {
                    param($Context, $Log)
                    # NuGet finds a file called Nuget.config by itself only where the case of a file name does not matter
                    $arguments = @('--configfile', 'Nuget.config', '-warnaserror') + $script:Allowed.Arguments
                    Invoke-DotnetRestoreStep $Context $Log @script:Build -Arguments $arguments
                }
            }
            @{
                Name = 'Build Debug'
                Part = 'build'
                Action = {
                    param($Context, $Log)
                    Invoke-DotnetBuildStep $Context $Log @script:Build @script:Allowed -Configuration Debug
                }
            }
            @{
                Name = 'Build Release'
                Part = 'build'
                Action = {
                    param($Context, $Log)
                    Invoke-DotnetBuildStep $Context $Log @script:Build @script:Allowed -Configuration Release
                }
            }
            @{
                Name = 'Migrations'
                Part = 'build'
                Action = {
                    param($Context, $Log)
                    $arguments = 'tool', 'restore', '--configfile', 'Nuget.config'
                    $restore = Invoke-DotnetStep $Context $Log @script:Build -Arguments $arguments
                    if ($restore.Status -ne 'PASS')
                    {
                        return $restore
                    }
                    Invoke-DotnetStep $Context $Log @script:Build -Arguments $script:PendingModelChanges
                }
            }
            @{
                Name = 'Test'
                Part = 'build'
                Action = {
                    param($Context, $Log)
                    Invoke-DotnetTestStep $Context $Log @script:Build -Configuration Release -HangTimeout 2m
                }
            }
            @{
                Name = 'CodeQL'
                Part = 'codeql'
                Action = {
                    param($Context, $Log)
                    Invoke-CodeQLStep $Context $Log -BuildCommand 'dotnet build AzzyBot.slnx -c Release --no-incremental'
                }
            }
        )

        # The events on which each workflow may start on its own
        Trigger = @{
            'backports.yml' = 'issue_comment'
            'codeql.yml' = 'schedule'
            'hcl-appscan-codesweep.yml' = 'pull_request'
            'images.yml' = 'push'
            'images-weekly.yml' = 'schedule'
            'links.yml' = 'schedule'
            'pull-request.yml' = 'pull_request'
            'pull-request-text.yml' = 'pull_request'
            'sonarcloud.yml' = 'push', 'schedule'
        }

        # The workflows that publish the images or a release, which may use no cache
        Publish = @('images-build.yml', 'images-publish.yml', 'images-weekly.yml', 'images.yml', 'release.yml')
    }
}

Export-ModuleMember -Function Get-LocalCheckProject
