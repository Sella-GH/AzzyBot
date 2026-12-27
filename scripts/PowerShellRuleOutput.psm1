# The rules of our own for what a script writes and returns.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

function Find-AvoidOutNullFinding
{
    <#
    .SYNOPSIS
    The pipes into Out-Null and the casts to [void].
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $message = 'Write $null = in front of it instead of a pipe into Out-Null or a cast to [void].'
    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        if ((Get-PowerShellRuleCommandName -Command $command) -eq 'Out-Null' -and
            $command.Parent -is [System.Management.Automation.Language.PipelineAst] -and
            $command.Parent.PipelineElements.IndexOf($command) -gt 0)
        {
            New-PowerShellRuleFinding -Extent $command.Extent -Message $message
        }
    }
    foreach ($cast in Get-PowerShellRuleNode -Context $Context -Type ConvertExpressionAst)
    {
        if ($cast.Type.TypeName.FullName -in 'void', 'System.Void')
        {
            New-PowerShellRuleFinding -Extent $cast.Extent -Message $message
        }
    }
}

function Find-AvoidConsoleOutputFinding
{
    <#
    .SYNOPSIS
    The writes to the standard output of the console.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($member in Get-PowerShellRuleNode -Context $Context -Type MemberExpressionAst, InvokeMemberExpressionAst)
    {
        if (-not $member.Static -or
            $member.Expression -isnot [System.Management.Automation.Language.TypeExpressionAst] -or
            $member.Expression.TypeName.FullName -notin 'Console', 'System.Console')
        {
            continue
        }
        if ($member -is [System.Management.Automation.Language.InvokeMemberExpressionAst])
        {
            $isOutput = "$($member.Member)" -in 'Write', 'WriteLine'
        }
        else
        {
            # A flush writes nothing of its own
            $isOutput = "$($member.Member)" -eq 'Out' -and -not (
                $member.Parent -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
                $member.Parent.Expression -eq $member -and "$($member.Parent.Member)" -eq 'Flush')
        }
        if ($isOutput)
        {
            New-PowerShellRuleFinding -Extent $member.Extent -Message 'Return the value or write it with Write-Output, or with Write-Host for the person who watches, instead of the console.'
        }
    }
}

function Find-AvoidCommaReturnFinding
{
    <#
    .SYNOPSIS
    The places that hand a list on as one object.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $message = 'Return the list, and let the caller write @(...) around the call.'
    foreach ($statement in Get-PowerShellRuleNode -Context $Context -Type ReturnStatementAst, PipelineAst)
    {
        $value = $statement
        if ($statement -is [System.Management.Automation.Language.ReturnStatementAst])
        {
            $value = $statement.Pipeline
        }
        elseif ($statement.Parent -isnot [System.Management.Automation.Language.NamedBlockAst] -or
            $statement.Parent.Parent.Parent -isnot [System.Management.Automation.Language.FunctionDefinitionAst])
        {
            # Only a statement of the function itself is its output, and any other list goes into an expression
            continue
        }
        if ($value -is [System.Management.Automation.Language.PipelineAst] -and $value.PipelineElements.Count -eq 1 -and
            $value.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst] -and
            $value.PipelineElements[0].Expression -is [System.Management.Automation.Language.ArrayLiteralAst] -and
            $value.PipelineElements[0].Expression.Elements.Count -eq 1)
        {
            New-PowerShellRuleFinding -Extent $statement.Extent -Message $message
        }
    }
    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        if ((Get-PowerShellRuleCommandName -Command $command) -eq 'Write-Output')
        {
            foreach ($parameter in Get-PowerShellRuleParameter -Command $command -Name NoEnumerate -MinimumLength 3)
            {
                New-PowerShellRuleFinding -Extent $parameter.Extent -Message $message
            }
        }
    }
    foreach ($call in Get-PowerShellRuleNode -Context $Context -Type InvokeMemberExpressionAst)
    {
        if ("$($call.Expression)" -eq '$PSCmdlet' -and "$($call.Member)" -eq 'WriteObject' -and
            ($null -eq $call.Arguments -or $call.Arguments.Count -eq 1 -or "$($call.Arguments[1])" -eq '$false'))
        {
            New-PowerShellRuleFinding -Extent $call.Extent -Message $message
        }
    }
}

Export-ModuleMember -Function Find-AvoidOutNullFinding, Find-AvoidConsoleOutputFinding, Find-AvoidCommaReturnFinding
