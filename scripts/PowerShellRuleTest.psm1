# The rules of our own for the assertions of a test.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

function Find-UseNamedErrorFinding
{
    <#
    .SYNOPSIS
    The assertions that expect an error and name neither its message nor its ID.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        if ((Get-PowerShellRuleCommandName -Command $command) -ne 'Should-Throw')
        {
            continue
        }
        # The first value without a name is the message, and a splatted variable may hold one
        $first = $command.CommandElements | Select-Object -Skip 1 -First 1
        $byPosition = $null -ne $first -and
        $first -isnot [System.Management.Automation.Language.CommandParameterAst]
        $splat = @($command.CommandElements | Where-Object {
                $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted
            })
        $names = @(
            Get-PowerShellRuleParameter -Command $command -Name 'ExceptionMessage' -MinimumLength 10
            Get-PowerShellRuleParameter -Command $command -Name 'FullyQualifiedErrorId' -MinimumLength 1
        )
        if (-not $byPosition -and $splat.Count -eq 0 -and $names.Count -eq 0)
        {
            $message = 'Name the error with -ExceptionMessage or -FullyQualifiedErrorId, because the test otherwise passes for any error, a mistake in the test included.'
            New-PowerShellRuleFinding -Extent $command.Extent -Message $message
        }
    }
}

Export-ModuleMember -Function Find-UseNamedErrorFinding
