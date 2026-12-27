# The rules of our own for the parameters of one file: their attributes, their types and the stated type of a result.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

function Get-DefinedFunction
{
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.FunctionDefinitionAst])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($definition in Get-PowerShellRuleNode -Context $Context -Type FunctionDefinitionAst)
    {
        # A method of a class takes neither attribute, and AvoidOwnType reports the class
        if ($definition.Parent -isnot [System.Management.Automation.Language.FunctionMemberAst])
        {
            $definition
        }
    }
}

# The function into whose output a statement writes for certain, or nothing
function Get-OutputFunction
{
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.FunctionDefinitionAst])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]$Node
    )

    for ($parent = $Node.Parent; $null -ne $parent; $parent = $parent.Parent)
    {
        if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst])
        {
            return $parent
        }
        # Every other parent, such as an assignment, brackets or a script block, can take the value for itself
        if (-not ($parent -is [System.Management.Automation.Language.StatementBlockAst] -or
                $parent -is [System.Management.Automation.Language.NamedBlockAst] -or
                $parent -is [System.Management.Automation.Language.ScriptBlockAst] -or
                $parent -is [System.Management.Automation.Language.IfStatementAst] -or
                $parent -is [System.Management.Automation.Language.LabeledStatementAst] -or
                $parent -is [System.Management.Automation.Language.TryStatementAst] -or
                $parent -is [System.Management.Automation.Language.CatchClauseAst] -or
                $parent -is [System.Management.Automation.Language.TrapStatementAst]))
        {
            return
        }
    }
}

# Whether a statement is an expression that writes a value whatever happens at run time
function Test-CertainValue
{
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.PipelineAst]$Pipeline
    )

    $element = $Pipeline.PipelineElements[0]
    if ($Pipeline.PipelineElements.Count -ne 1 -or
        $element -isnot [System.Management.Automation.Language.CommandExpressionAst] -or
        $element.Redirections.Count -gt 0)
    {
        return $false
    }

    $expression = $element.Expression
    if ($expression -is [System.Management.Automation.Language.ConvertExpressionAst])
    {
        return $expression.Type.TypeName.FullName -ne 'void'
    }
    if ($expression -is [System.Management.Automation.Language.UnaryExpressionAst])
    {
        return $expression.TokenKind -notin 'PlusPlus', 'MinusMinus', 'PostfixPlusPlus', 'PostfixMinusMinus'
    }

    return $expression -is [System.Management.Automation.Language.VariableExpressionAst] -or
    $expression -is [System.Management.Automation.Language.ConstantExpressionAst] -or
    $expression -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -or
    $expression -is [System.Management.Automation.Language.HashtableAst] -or
    $expression -is [System.Management.Automation.Language.ArrayLiteralAst] -or
    $expression -is [System.Management.Automation.Language.BinaryExpressionAst]
}

function Find-UseCmdletBindingFinding
{
    <#
    .SYNOPSIS
    The functions with parameters and the started scripts with a param block that lack [CmdletBinding()].
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($definition in Get-DefinedFunction -Context $Context)
    {
        if (@(Get-PowerShellRuleDeclaredParameter -FunctionDefinition $definition).Count -gt 0 -and
            @(Get-PowerShellRuleAttribute -ParamBlock $definition.Body.ParamBlock -Name CmdletBinding).Count -eq 0)
        {
            New-PowerShellRuleFinding -Extent $definition.Extent -Message "Give $($definition.Name) a param block with [CmdletBinding()], because a call with a wrong name otherwise runs with an empty value."
        }
    }

    $block = $Context.Ast.ParamBlock
    if ($Context.Kind -eq 'Script' -and $null -ne $block -and
        @(Get-PowerShellRuleAttribute -ParamBlock $block -Name CmdletBinding).Count -eq 0)
    {
        New-PowerShellRuleFinding -Extent $block.Extent -Message 'Put [CmdletBinding()] in front of the param block of the script, because a call with a wrong name otherwise runs with an empty value.'
    }
}

function Find-UseParameterTypeFinding
{
    <#
    .SYNOPSIS
    The parameters of functions and started scripts without a type.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $declared = @(
        foreach ($definition in Get-DefinedFunction -Context $Context)
        {
            Get-PowerShellRuleDeclaredParameter -FunctionDefinition $definition
        }
        if ($Context.Kind -eq 'Script' -and $null -ne $Context.Ast.ParamBlock)
        {
            $Context.Ast.ParamBlock.Parameters
        }
    )
    foreach ($parameter in $declared)
    {
        if (@($parameter.Attributes |
                    Where-Object { $_ -is [System.Management.Automation.Language.TypeConstraintAst] }).Count -eq 0)
        {
            New-PowerShellRuleFinding -Extent $parameter.Extent -Message "Give -$($parameter.Name.VariablePath.UserPath) a type, [object] where anything may come, so that the missing limit is visible."
        }
    }
}

function Find-UseNamedParameterFinding
{
    <#
    .SYNOPSIS
    The started scripts whose parameters can be given by their position without saying so.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $block = $Context.Ast.ParamBlock
    if ($Context.Kind -ne 'Script' -or $null -eq $block -or $block.Parameters.Count -eq 0)
    {
        return
    }

    $named = @(Get-PowerShellRuleAttribute -ParamBlock $block -Name CmdletBinding |
            ForEach-Object { $_.NamedArguments } |
            Where-Object { $_.ArgumentName -eq 'PositionalBinding' -and $_.Argument.Extent.Text -eq '$false' })
    if ($named.Count -eq 0)
    {
        New-PowerShellRuleFinding -Extent $block.Extent -Message 'Write [CmdletBinding(PositionalBinding = $false)] and state a Position where the script wants one, so that no value lands in a parameter by its place.'
    }
}

function Find-UseOutputTypeFinding
{
    <#
    .SYNOPSIS
    The functions that return a value for certain and do not state its type with [OutputType()].
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $returning = [System.Collections.Generic.HashSet[System.Management.Automation.Language.FunctionDefinitionAst]]::new()
    foreach ($statement in Get-PowerShellRuleNode -Context $Context -Type ReturnStatementAst, PipelineAst)
    {
        if ($statement -is [System.Management.Automation.Language.ReturnStatementAst])
        {
            if ($null -eq $statement.Pipeline)
            {
                continue
            }
        }
        # The condition of an if or a loop is a pipeline too and stands in no block
        elseif (-not (($statement.Parent -is [System.Management.Automation.Language.StatementBlockAst] -or
                    $statement.Parent -is [System.Management.Automation.Language.NamedBlockAst]) -and
                (Test-CertainValue -Pipeline $statement)))
        {
            continue
        }
        $owner = Get-OutputFunction -Node $statement
        if ($null -ne $owner)
        {
            $null = $returning.Add($owner)
        }
    }

    foreach ($definition in Get-DefinedFunction -Context $Context)
    {
        if ($returning.Contains($definition) -and
            @(Get-PowerShellRuleAttribute -ParamBlock $definition.Body.ParamBlock -Name OutputType).Count -eq 0)
        {
            New-PowerShellRuleFinding -Extent $definition.Extent -Message "State what $($definition.Name) returns with [OutputType()] in front of its param block."
        }
    }
}

Export-ModuleMember -Function Find-UseCmdletBindingFinding, Find-UseParameterTypeFinding,
Find-UseNamedParameterFinding, Find-UseOutputTypeFinding
