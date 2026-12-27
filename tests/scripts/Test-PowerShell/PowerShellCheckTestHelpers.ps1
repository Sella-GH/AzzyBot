# The set-up that the Pester tests of Test-PowerShell.ps1 share, on top of TestHelpers.ps1. Dot-source it after TestHelpers.ps1 in the BeforeAll of a test file:
#   . (Join-Path $PSScriptRoot 'PowerShellCheckTestHelpers.ps1')

$script:Script = Join-Path $script:Scripts 'Test-PowerShell.ps1'

# The head with which a started script passes our own rules
$script:Head = @(
    '#Requires -Version 7.6'
    ''
    '<#'
    '.SYNOPSIS'
    'Writes a letter.'
    '#>'
    'Set-StrictMode -Version Latest'
    '$ErrorActionPreference = ''Stop'''
) -join "`n"

function script:New-AnalyzerRepository
{
    <#
    .SYNOPSIS
    A small repository with the settings and one script.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Name, [string]$Content)

    $repository = New-Repository $Name @{ 'a.ps1' = @($Content) }
    Copy-Item (Join-Path $script:Root 'PSScriptAnalyzerSettings.psd1') $repository

    return $repository
}

function script:Copy-Check
{
    <#
    .SYNOPSIS
    A copy of the check with what it needs, in the folder scripts of a repository.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Repository)

    $folder = Join-Path $Repository 'scripts'
    $null = New-Item -ItemType Directory -Path $folder
    $needed = @(
        Join-Path $script:Scripts 'Test-PowerShell.ps1'
        Join-Path $script:Scripts 'GitBase.psm1'
        Join-Path $script:Scripts 'GitCommand.psm1'
        Join-Path $script:Scripts 'ProcessRunner.psm1'
        Join-Path $script:Scripts 'PinnedModule.psm1'
        Join-Path $script:Scripts 'LocalCheckTestGraph.psm1'
        Join-Path $script:Scripts 'LocalCheckTools.psm1'
        Join-Path $script:Scripts 'LocalCheckStorage.psm1'
        Join-Path $script:Scripts 'PinnedArchive.psm1'
        Join-Path $script:Scripts 'PowerShellCheckScope.psm1'
        Join-Path $script:Scripts 'PowerShellParameterName.psm1'
        Join-Path $script:Scripts 'PowerShellRules.psm1'
        Join-Path $script:Scripts 'PowerShellRuleContext.psm1'
        Join-Path $script:Scripts 'PowerShellRuleCall.psm1'
        Join-Path $script:Scripts 'PowerShellRuleFlow.psm1'
        Join-Path $script:Scripts 'PowerShellRuleModule.psm1'
        Join-Path $script:Scripts 'PowerShellRuleOperator.psm1'
        Join-Path $script:Scripts 'PowerShellRuleOutput.psm1'
        Join-Path $script:Scripts 'PowerShellRuleParameter.psm1'
        Join-Path $script:Scripts 'PowerShellRuleProgram.psm1'
        Join-Path $script:Scripts 'PowerShellRuleScript.psm1'
        Join-Path $script:Scripts 'PowerShellRuleTest.psm1'
        Join-Path $script:Scripts 'PowerShellRuleText.psm1'
        Join-Path $script:Scripts 'tool-pins.json'
    )
    Copy-Item -Path $needed -Destination $folder

    return Join-Path $folder 'Test-PowerShell.ps1'
}

function script:New-CheckedRepository
{
    <#
    .SYNOPSIS
    A repository that holds the check and the files on main, with the branch change checked out.
    .DESCRIPTION
    A test of which files are analysed needs no more than two rules and a stand-in for our own, which loads one module of the rules, so that a run takes less time.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Name, [hashtable]$File = @{})

    $repository = New-AnalyzerRepository $Name "$($script:Head)`nWrite-Output 'a'"
    $null = Copy-Check $repository
    Set-RepositoryFile $repository 'PSScriptAnalyzerSettings.psd1' @(
        '@{'
        '    IncludeRules = @(''PSAvoidSemicolonsAsLineTerminators'', ''PSPlaceOpenBrace'')'
        '    ExcludeRules = @()'
        '    Rules = @{'
        '        PSAvoidSemicolonsAsLineTerminators = @{ Enable = $true }'
        '        PSPlaceOpenBrace = @{ Enable = $true; OnSameLine = $false }'
        '        PSUseCorrectCasing = @{ Enable = $false }'
        '    }'
        '}'
    )
    Set-RepositoryFile $repository 'scripts/PowerShellRules.psm1' @(
        'Import-Module (Join-Path $PSScriptRoot ''PowerShellRuleText.psm1'')'
        'function Measure-Nothing { [CmdletBinding()] param([System.Management.Automation.Language.ScriptBlockAst]$ScriptBlockAst) }'
        'Export-ModuleMember -Function Measure-Nothing'
    )
    foreach ($key in $File.Keys)
    {
        Set-RepositoryFile $repository $key $File[$key]
    }
    git -C $repository add --all
    git -C $repository commit --quiet --message two
    git -C $repository checkout --quiet -b change

    return $repository
}

function script:Invoke-Check
{
    <#
    .SYNOPSIS
    The check of this repository over another one.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Repository, [string[]]$Argument = @())

    return Invoke-ChildScript $script:Script (@('-Path', $Repository) + $Argument)
}

function script:Invoke-HeldCheck
{
    <#
    .SYNOPSIS
    The check that the repository holds, over that repository.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Repository, [string[]]$Argument = @())

    return Invoke-ChildScript (Join-Path $Repository 'scripts/Test-PowerShell.ps1') $Argument
}
