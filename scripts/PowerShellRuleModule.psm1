# The rules of our own for the form of a module, its types and the help of what it exports.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

function Find-UseExportListFinding
{
    <#
    .SYNOPSIS
    The modules that do not end with one list of the functions that they export.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    if ($Context.Kind -ne 'Module')
    {
        return
    }

    $message = 'End the module with one Export-ModuleMember -Function that names each function that others may call, without a wildcard.'
    $calls = @(Get-PowerShellRuleNode -Context $Context -Type CommandAst |
            Where-Object { (Get-PowerShellRuleCommandName -Command $_) -eq 'Export-ModuleMember' })
    if ($calls.Count -ne 1)
    {
        $extent = if ($calls.Count -eq 0) { $Context.Ast.Extent } else { $calls[1].Extent }
        New-PowerShellRuleFinding -Extent $extent -Message $message
        return
    }

    $call = $calls[0]
    $last = if ($null -ne $Context.Ast.EndBlock) { @($Context.Ast.EndBlock.Statements) | Select-Object -Last 1 }
    $parameter = @(Get-PowerShellRuleParameter -Command $call -Name Function -MinimumLength 2) | Select-Object -First 1
    if ($last -ne $call.Parent -or $null -eq $parameter)
    {
        New-PowerShellRuleFinding -Extent $call.Extent -Message $message
        return
    }
    $names = $parameter.Argument
    if ($null -eq $names)
    {
        $names = @($call.CommandElements) | Select-Object -Skip ($call.CommandElements.IndexOf($parameter) + 1) -First 1
    }
    if ($null -eq $names -or @($names.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                    $node.Value -match '[*?\[]'
                }, $true)).Count -gt 0)
    {
        New-PowerShellRuleFinding -Extent $call.Extent -Message $message
    }
}

function Find-AvoidOwnTypeFinding
{
    <#
    .SYNOPSIS
    The classes and enumerations.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($type in Get-PowerShellRuleNode -Context $Context -Type TypeDefinitionAst)
    {
        New-PowerShellRuleFinding -Extent $type.Extent -Message 'Return a [pscustomobject] and limit a value with [ValidateSet()], instead of a class or an enumeration that Import-Module does not load.'
    }
}

function Find-UseOutputsHelpFinding
{
    <#
    .SYNOPSIS
    The exported functions that return an object of our own and whose help does not name its members.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    if ($Context.Kind -ne 'Module')
    {
        return
    }

    $exported = @(
        foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
        {
            if ((Get-PowerShellRuleCommandName -Command $command) -eq 'Export-ModuleMember')
            {
                foreach ($text in $command.FindAll({
                            param($node)
                            $node -is [System.Management.Automation.Language.StringConstantExpressionAst]
                        }, $true))
                {
                    $text.Value
                }
            }
        }
    )
    foreach ($definition in Get-PowerShellRuleNode -Context $Context -Type FunctionDefinitionAst)
    {
        if ($definition.Name -notin $exported)
        {
            continue
        }
        $attributes = @(Get-PowerShellRuleAttribute -ParamBlock $definition.Body.ParamBlock -Name OutputType)
        if (@($attributes | Where-Object { $_.Extent.Text -match '\bPS(Custom)?Object\b' }).Count -eq 0)
        {
            continue
        }
        $help = $definition.GetHelpContent()
        if ($null -eq $help -or [string]::IsNullOrWhiteSpace("$($help.Outputs)"))
        {
            New-PowerShellRuleFinding -Extent $definition.Extent -Message "Add .OUTPUTS to the help of $($definition.Name) with the members of the object that it returns, because [pscustomobject] names none of them."
        }
    }
}

Export-ModuleMember -Function Find-UseOutputsHelpFinding, Find-UseExportListFinding, Find-AvoidOwnTypeFinding
