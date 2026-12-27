# A reader of the expressions of GitHub Actions, for the rules of the workflow form that look into them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A text in single quotes can hold the braces that would otherwise end the expression
$script:Expression = [regex]::new('\$\{\{(?<body>(?:''(?:[^'']|'''')*''|(?!\}\}).)*?)\}\}', 'CultureInvariant, Singleline')
$script:Literal = [regex]::new('''(?:[^'']|'''')*''', 'CultureInvariant')
$script:Token = [regex]::new(
    '''(?:[^'']|'''')*''|&&|\|\||==|!=|<=|>=|[<>!()\[\],.*]|[A-Za-z_][A-Za-z0-9_-]*|[^\s''&|=!<>()\[\],.*]+',
    'CultureInvariant')
# The functions whose result is true or false
$script:Question = @('contains', 'startsWith', 'endsWith', 'success', 'failure', 'cancelled', 'always')
$script:Comparison = @('==', '!=', '<', '<=', '>', '>=')

function Get-WorkflowExpression
{
    <#
    .SYNOPSIS
    The expressions in the value of an entry.
    .DESCRIPTION
    With Condition the whole value is one expression where it has no ${{ }}, as in the key if.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Index, the line where the expression starts, and Body.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        [switch]$Condition
    )

    if ($WorkflowEntry.Text.Count -eq 0)
    {
        return
    }
    $text = @(foreach ($line in $WorkflowEntry.Text) { $line.Text }) -join "`n"
    $found = @($script:Expression.Matches($text))
    if ($found.Count -eq 0 -and $Condition)
    {
        return [pscustomobject]@{ Index = $WorkflowEntry.Text[0].Index; Body = $text }
    }
    foreach ($match in $found)
    {
        $number = $text.Substring(0, $match.Index).Split("`n").Count - 1
        [pscustomobject]@{ Index = $WorkflowEntry.Text[$number].Index; Body = $match.Groups['body'].Value }
    }
}

function Get-ExpressionCode
{
    <#
    .SYNOPSIS
    An expression with its texts emptied, so that a search finds only code.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Body
    )

    return $script:Literal.Replace($Body, "''")
}

function Test-BooleanOperand
{
    <#
    .SYNOPSIS
    Whether an operand is true or false by itself.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$ExpressionItem
    )

    if ($ExpressionItem.Count -eq 0)
    {
        return $false
    }
    $words = @(foreach ($entry in $ExpressionItem) { $entry.Text })
    if ($words[0] -ceq '!' -or @($words | Where-Object { $_ -cin $script:Comparison }).Count -gt 0)
    {
        return $true
    }
    if ($ExpressionItem.Count -eq 1)
    {
        return $ExpressionItem[0].Boolean
    }

    return $words.Count -eq 2 -and $words[0] -in $script:Question -and $words[1] -ceq '('
}

function Measure-ExpressionLevel
{
    <#
    .SYNOPSIS
    Reads one level of brackets of an expression, from one comma or bracket to the next.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Choice, whether && is followed by || as a choice, and Boolean, whether each operand is true or false.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$ExpressionItem
    )

    $segments = [System.Collections.Generic.List[object]]::new()
    $operands = [System.Collections.Generic.List[object]]::new()
    $operand = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in @($ExpressionItem) + [pscustomobject]@{ Text = '||'; Boolean = $false })
    {
        if ($entry.Text -cne '&&' -and $entry.Text -cne '||')
        {
            $operand.Add($entry)
            continue
        }
        $operands.Add((Test-BooleanOperand -ExpressionItem $operand.ToArray()))
        $operand.Clear()
        if ($entry.Text -ceq '||')
        {
            $segments.Add($operands.ToArray())
            $operands.Clear()
        }
    }

    $choice = $false
    $rest = $true
    # From the end, so that the fallback of each segment is what was seen already
    for ($i = $segments.Count - 1; $i -ge 0; $i--)
    {
        $segment = @($segments[$i])
        if ($i -lt $segments.Count - 1 -and $segment.Count -gt 1 -and -not ($segment[-1] -and $rest))
        {
            $choice = $true
        }
        $rest = $rest -and $segment -notcontains $false
    }

    return [pscustomobject]@{ Choice = $choice; Boolean = $rest }
}

function Test-WorkflowChoice
{
    <#
    .SYNOPSIS
    Whether an expression chooses a value with condition && value || fallback.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Body
    )

    $levels = [System.Collections.Generic.Stack[pscustomobject]]::new()
    $level = [pscustomobject]@{ Item = [System.Collections.Generic.List[object]]::new(); Listed = $false }
    foreach ($token in $script:Token.Matches($Body))
    {
        switch -CaseSensitive ($token.Value)
        {
            { $_ -ceq '(' -or $_ -ceq '[' }
            {
                $levels.Push($level)
                $level = [pscustomobject]@{ Item = [System.Collections.Generic.List[object]]::new(); Listed = $false }
                break
            }
            { $_ -ceq ')' -or $_ -ceq ']' }
            {
                $measure = Measure-ExpressionLevel -ExpressionItem $level.Item.ToArray()
                if ($measure.Choice)
                {
                    return $true
                }
                if ($levels.Count -eq 0)
                {
                    break
                }
                $boolean = $_ -ceq ')' -and -not $level.Listed -and $measure.Boolean
                $level = $levels.Pop()
                $level.Item.Add([pscustomobject]@{ Text = $_ -ceq ')' ? '(' : '['; Boolean = $boolean })
                break
            }
            ','
            {
                if ((Measure-ExpressionLevel -ExpressionItem $level.Item.ToArray()).Choice)
                {
                    return $true
                }
                $level.Item.Clear()
                $level.Listed = $true
                break
            }
            default { $level.Item.Add([pscustomobject]@{ Text = $_; Boolean = $false }) }
        }
    }

    return (Measure-ExpressionLevel -ExpressionItem $level.Item.ToArray()).Choice
}

function Get-WorkflowSecretRead
{
    <#
    .SYNOPSIS
    The stored secrets that an expression reads, as it names them.
    .DESCRIPTION
    GITHUB_TOKEN is not stored, because each run gets its own.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Body
    )

    $tokens = @(foreach ($match in $script:Token.Matches($Body)) { $match.Value })
    for ($i = 0; $i -lt $tokens.Count; $i++)
    {
        if ($tokens[$i] -ne 'secrets' -or ($i -gt 0 -and $tokens[$i - 1] -ceq '.'))
        {
            continue
        }
        $next = $i + 1 -lt $tokens.Count ? $tokens[$i + 1] : ''
        if ($next -ceq '[')
        {
            $name = $i + 2 -lt $tokens.Count ? $tokens[$i + 2] : ''
            if ($name -ne "'GITHUB_TOKEN'")
            {
                "secrets[$($name -cmatch "^'" ? $name : '...')]"
            }
        }
        elseif ($next -cne '.')
        {
            'secrets'
        }
        elseif ($i + 2 -lt $tokens.Count -and $tokens[$i + 2] -ne 'GITHUB_TOKEN')
        {
            "secrets.$($tokens[$i + 2])"
        }
    }
}

Export-ModuleMember -Function Get-WorkflowExpression, Get-ExpressionCode, Test-WorkflowChoice,
Get-WorkflowSecretRead
