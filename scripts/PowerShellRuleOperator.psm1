# The rules of our own for operators: assignments, the order of operators and type tests.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

# The variants of an operator that differ only in the capital letters are one kind
$script:Kinds = @{
    Csplit = 'Split'
    Isplit = 'Split'
    Creplace = 'Replace'
    Ireplace = 'Replace'
    Cin = 'In'
    Iin = 'In'
    Cnotin = 'NotIn'
    Inotin = 'NotIn'
}
# The operators whose order beside another one is easy to get wrong
$script:Surprising = 'Format', 'QuestionQuestion', 'Band', 'Bor', 'Bxor', 'Join', 'Csplit', 'Isplit'
# A comma list on the right of these is the usual form
$script:TakingList = 'Format', 'In', 'NotIn', 'Replace', 'Split', 'Join'

function Find-AvoidNestedAssignmentFinding
{
    <#
    .SYNOPSIS
    The assignments that stand inside an expression, a condition or another assignment.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($assignment in Get-PowerShellRuleNode -Context $Context -Type AssignmentStatementAst)
    {
        $allowed = $false
        $child = $assignment
        while ($null -ne $child.Parent -and -not $allowed)
        {
            $parent = $child.Parent
            if ($child -eq $assignment -and
                ($parent -is [System.Management.Automation.Language.NamedBlockAst] -or
                $parent -is [System.Management.Automation.Language.StatementBlockAst]))
            {
                $allowed = $true
            }
            elseif ($parent -is [System.Management.Automation.Language.WhileStatementAst] -or
                $parent -is [System.Management.Automation.Language.DoWhileStatementAst] -or
                $parent -is [System.Management.Automation.Language.DoUntilStatementAst])
            {
                $allowed = $parent.Condition -eq $child
            }
            elseif ($parent -is [System.Management.Automation.Language.ForStatementAst])
            {
                $allowed = $child -eq $parent.Initializer -or $child -eq $parent.Condition -or
                $child -eq $parent.Iterator
            }
            $child = $parent
        }
        if (-not $allowed)
        {
            New-PowerShellRuleFinding -Extent $assignment.Extent -Message 'Write the assignment as a statement of its own, because a reader takes = inside an expression for a comparison.'
        }
    }
}

function Find-UseOperatorBracketsFinding
{
    <#
    .SYNOPSIS
    The operators that stand beside one of another order without brackets.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($binary in Get-PowerShellRuleNode -Context $Context -Type BinaryExpressionAst)
    {
        $operator = "$($binary.Operator)"
        $kind = if ($script:Kinds.ContainsKey($operator)) { $script:Kinds[$operator] } else { $operator }
        $unclear = $false
        foreach ($operand in $binary.Left, $binary.Right)
        {
            if ($operand -is [System.Management.Automation.Language.ArrayLiteralAst])
            {
                $unclear = $unclear -or -not ($operand -eq $binary.Right -and $kind -in $script:TakingList)
            }
            elseif ($operand -is [System.Management.Automation.Language.BinaryExpressionAst] -and
                $operand.Operator -ne $binary.Operator)
            {
                $unclear = $unclear -or $operator -in $script:Surprising -or
                "$($operand.Operator)" -in $script:Surprising
            }
        }
        if ($unclear)
        {
            New-PowerShellRuleFinding -Extent $binary.Extent -Message 'Put brackets around the operands that belong together, because the order of these operators differs from other languages.'
        }
    }
}

function Find-AvoidShortObjectTypeFinding
{
    <#
    .SYNOPSIS
    The type tests with [pscustomobject] or [psobject].
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($binary in Get-PowerShellRuleNode -Context $Context -Type BinaryExpressionAst)
    {
        if ("$($binary.Operator)" -in 'Is', 'IsNot' -and
            $binary.Right -is [System.Management.Automation.Language.TypeExpressionAst] -and
            $binary.Right.TypeName.FullName -in 'pscustomobject', 'psobject', 'System.Management.Automation.PSObject')
        {
            New-PowerShellRuleFinding -Extent $binary.Extent -Message 'Test for [System.Management.Automation.PSCustomObject], because nearly every value that comes out of a command passes the shorter type.'
        }
    }
}

Export-ModuleMember -Function Find-AvoidNestedAssignmentFinding, Find-UseOperatorBracketsFinding,
Find-AvoidShortObjectTypeFinding
