# The step of the local check that runs zizmor over the workflows, the actions and the settings of Dependabot.
# docs/500-operations/110-form-of-a-workflow.md#what-zizmor-looks-for describes the step, its settings and the waiver.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTools.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowTrigger.psm1')

function Invoke-ZizmorStep
{
    <#
    .SYNOPSIS
    zizmor over the folder .github, without the network and with the shared settings.
    .DESCRIPTION
    A token or a setting of the machine reaches zizmor nowhere, because it would go online with the one and hide findings with the other.
    A file that zizmor cannot read fails the step, because it would otherwise only be left out.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    # zizmor fails when it finds nothing to read
    if (@(Get-WorkflowFile -Root $Context.Root).Count -eq 0)
    {
        return New-StepResult -Status PASS -Detail 'no workflow'
    }
    $zizmor = Install-PinnedTool -Name zizmor
    $environment = @{}
    foreach ($name in @('GH_TOKEN', 'GITHUB_TOKEN') + @(Get-ChildItem -Path Env:ZIZMOR_* | ForEach-Object Name))
    {
        $environment[$name] = $null
    }
    $arguments = @('--offline', '--strict-collection', '--no-progress', '--color=never', '--config=.github/zizmor.yml', '.github')
    Push-Location -LiteralPath $Context.Root
    try
    {
        $code = Invoke-Logged $Log $zizmor $arguments -Environment $environment
    }
    finally
    {
        Pop-Location
    }
    if ($code -eq 0)
    {
        return New-StepResult -Status PASS
    }

    # 11 to 14 stand for findings, by the highest severity, and every other code for a run that failed
    return New-StepResult -Status FAIL -Detail ($code -in 11..14 ? 'findings in the log' : "exit code $code")
}

Export-ModuleMember -Function Invoke-ZizmorStep
