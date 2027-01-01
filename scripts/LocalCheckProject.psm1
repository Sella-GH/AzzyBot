# What the local check runs for this repository besides the general parts and steps.
# docs/500-operations/030-local-check.md#the-project-module describes the keys.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCodeQL.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckDocfx.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckDotnet.psm1')

# What every .NET step takes
$script:Build = @{ Project = 'AzzyBot.slnx' }
# It is not in the solution, because it needs a database server, and the tests of the solution need none
$script:IntegrationTest = @{ Project = 'tests/AzzyBot.Bot.IntegrationTests/AzzyBot.Bot.IntegrationTests.csproj' }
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
            @{ Name = 'site' }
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
            @{
                Pattern = @('.config/dotnet-tools.json', 'docs/300-guides/*', 'docs/site/*')
                Part = 'site'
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
                Name = 'Integration tests'
                Part = 'build'
                MaySkip = 'The pull request check runs them on GitHub, where a skipped step fails'
                Action = {
                    param($Context, $Log)
                    if (-not $env:AZZYBOT_TEST_DATABASE)
                    {
                        throw [System.NotSupportedException]::new('AZZYBOT_TEST_DATABASE names no PostgreSQL server')
                    }
                    $arguments = @('--configfile', '../../Nuget.config', '-warnaserror') + $script:Allowed.Arguments
                    $restore = Invoke-DotnetRestoreStep $Context $Log @script:IntegrationTest -Arguments $arguments
                    if ($restore.Status -ne 'PASS')
                    {
                        return $restore
                    }
                    $configuration = @{ Configuration = 'Release' }
                    $build = Invoke-DotnetBuildStep $Context $Log @script:IntegrationTest @script:Allowed @configuration
                    if ($build.Status -ne 'PASS')
                    {
                        return $build
                    }
                    Invoke-DotnetTestStep $Context $Log @script:IntegrationTest @configuration -HangTimeout 2m
                }
            }
            @{
                Name = 'Site tools'
                Part = 'site'
                Action = {
                    param($Context, $Log)
                    Invoke-DocfxRestoreStep $Context $Log
                }
            }
            @{
                Name = 'Site'
                Part = 'site'
                Action = {
                    param($Context, $Log)
                    Invoke-DocfxBuildStep $Context $Log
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
            'site-on-merge.yml' = 'push'
            'sonarcloud.yml' = 'push', 'schedule'
        }

        # The workflows that publish the images, a release or the site, which may use no cache
        Publish = @(
            'images-build.yml', 'images-publish.yml', 'images-weekly.yml', 'images.yml',
            'release.yml', 'site.yml', 'site-on-merge.yml'
        )
    }
}

Export-ModuleMember -Function Get-LocalCheckProject
