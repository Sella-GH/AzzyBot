# The rules of our own for the flow of a script: loops, pipelines, chains and the handling of errors.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

function Find-AvoidLooseLoopControlFinding
{
    <#
    .SYNOPSIS
    The break and continue statements with no loop and no switch around them.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($statement in Get-PowerShellRuleNode -Context $Context -Type BreakStatementAst, ContinueStatementAst)
    {
        $parent = $statement.Parent
        while ($null -ne $parent -and $parent -isnot [System.Management.Automation.Language.ScriptBlockAst] -and
            $parent -isnot [System.Management.Automation.Language.LoopStatementAst] -and
            $parent -isnot [System.Management.Automation.Language.SwitchStatementAst])
        {
            $parent = $parent.Parent
        }
        if ($parent -is [System.Management.Automation.Language.ScriptBlockAst])
        {
            New-PowerShellRuleFinding -Extent $statement.Extent -Message 'Use return or a loop, because break and continue without a loop in the same block end more than the block, up to the whole script.'
        }
    }
}

function Find-AvoidPipelineChainFinding
{
    <#
    .SYNOPSIS
    The chains with && and ||.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($chain in Get-PowerShellRuleNode -Context $Context -Type PipelineChainAst)
    {
        if ($chain.Parent -isnot [System.Management.Automation.Language.PipelineChainAst])
        {
            New-PowerShellRuleFinding -Extent $chain.Extent -Message 'Write the commands on lines of their own and check what failed, instead of chaining them with && or ||.'
        }
    }
}

function Find-AvoidErrorSignFinding
{
    <#
    .SYNOPSIS
    The reads of $? and $Error.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($variable in Get-PowerShellRuleNode -Context $Context -Type VariableExpressionAst)
    {
        if ($variable.VariablePath.UserPath -notmatch '^(global:)?(\?|Error)\z' -or
            $variable.Parent -is [System.Management.Automation.Language.ParameterAst] -or
            ($variable.Parent -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $variable.Parent.Left -eq $variable))
        {
            continue
        }
        New-PowerShellRuleFinding -Extent $variable.Extent -Message 'Handle the failure with try and catch, instead of reading $? or $Error.'
    }
}

function Test-ListAtHand
{
    # Whether an expression is a list that is there already, and not one command in brackets
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.ExpressionAst]$Expression
    )

    if ($Expression -is [System.Management.Automation.Language.VariableExpressionAst] -or
        $Expression -is [System.Management.Automation.Language.MemberExpressionAst])
    {
        return $true
    }
    if ($Expression -is [System.Management.Automation.Language.ParenExpressionAst])
    {
        $statements = @($Expression.Pipeline)
    }
    elseif ($Expression -is [System.Management.Automation.Language.SubExpressionAst] -or
        $Expression -is [System.Management.Automation.Language.ArrayExpressionAst])
    {
        $statements = @($Expression.SubExpression.Statements)
    }
    else
    {
        return $false
    }

    return -not ($statements.Count -eq 1 -and
        $statements[0] -is [System.Management.Automation.Language.PipelineAst] -and
        $statements[0].PipelineElements.Count -eq 1 -and
        $statements[0].PipelineElements[0] -is [System.Management.Automation.Language.CommandAst])
}

function Find-AvoidPipedListFinding
{
    <#
    .SYNOPSIS
    The lists that are there already and go straight into ForEach-Object.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    if ($Context.Kind -notin 'Module', 'Script')
    {
        return
    }

    foreach ($pipeline in Get-PowerShellRuleNode -Context $Context -Type PipelineAst)
    {
        $elements = $pipeline.PipelineElements
        if ($elements.Count -lt 2 -or
            $elements[0] -isnot [System.Management.Automation.Language.CommandExpressionAst] -or
            $elements[1] -isnot [System.Management.Automation.Language.CommandAst] -or
            (Get-PowerShellRuleCommandName -Command $elements[1]) -notin 'ForEach-Object', 'foreach', '%')
        {
            continue
        }
        # Only the command runs its block in parallel, which no statement does
        if (@(Get-PowerShellRuleParameter -Command $elements[1] -Name Parallel -MinimumLength 3).Count -eq 0 -and
            (Test-ListAtHand -Expression $elements[0].Expression))
        {
            New-PowerShellRuleFinding -Extent $pipeline.Extent -Message 'Go through a list that is there already with a foreach statement, instead of a pipe into ForEach-Object.'
        }
    }
}

function Find-UseCatchTypeFinding
{
    <#
    .SYNOPSIS
    The catch blocks that take every error and neither pass it on nor say why.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    if ($Context.Kind -notin 'Module', 'Script')
    {
        return
    }

    $last = if ($Context.Kind -eq 'Script' -and $null -ne $Context.Ast.EndBlock)
    {
        @($Context.Ast.EndBlock.Statements) | Select-Object -Last 1
    }
    foreach ($clause in Get-PowerShellRuleNode -Context $Context -Type CatchClauseAst)
    {
        $broad = $clause.IsCatchAll
        foreach ($type in $clause.CatchTypes)
        {
            $broad = $broad -or $type.TypeName.FullName -match '^((System\.)?(System)?Exception|(System\.Management\.Automation\.)?RuntimeException)\z'
        }
        if (-not $broad -or $clause.Parent -eq $last)
        {
            continue
        }
        $passedOn = $clause.Body.Find({
                param($node)
                $node -is [System.Management.Automation.Language.ThrowStatementAst] -or
                ($node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and "$($node.Member)" -eq 'ThrowTerminatingError')
            }, $true)
        if ($null -ne $passedOn)
        {
            continue
        }
        $comments = @($Context.Token | Where-Object {
                $_.Kind -eq 'Comment' -and $_.Extent.StartOffset -ge $clause.Extent.StartOffset -and
                $_.Extent.EndOffset -le $clause.Extent.EndOffset
            })
        if ($comments.Count -eq 0)
        {
            New-PowerShellRuleFinding -Extent $clause.Extent -Message 'Name the type that this catch handles, pass the error on with throw, or say in a comment inside the block why it takes every error.'
        }
    }
}

Export-ModuleMember -Function Find-AvoidPipedListFinding, Find-UseCatchTypeFinding,
Find-AvoidLooseLoopControlFinding, Find-AvoidPipelineChainFinding, Find-AvoidErrorSignFinding
