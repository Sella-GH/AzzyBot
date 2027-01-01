# The messages of scripts, that is the text of an exception, an error, a warning, a step result, output and a console line in PowerShell and of a printf or an echo in a hook, and the rule user-text-semicolon over them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')

# The commands whose string arguments a person reads
$script:MessageCommand = @('Write-Error', 'Write-Warning', 'Write-Host', 'Write-Output', 'New-StepResult')
$script:Console = [regex]::new('^\[(?:System\.)?Console\](?:::(?:Error|Out))?\z', 'IgnoreCase')
# A $(...) with the brackets inside it, one level deep. A bracket in quotes or behind a backslash is text
$script:Quoted = '[^()"''\\]+|\\.|"(?:[^"\\]|\\.)*"|''[^'']*'''
$script:Expansion = '\$\((?>' + $script:Quoted + '|\((?>' + $script:Quoted + ')*\))*\)'
# A printf or an echo where a command can start, with all its arguments, of which the quoted ones are the text. A ${...} and a $(...) between them are code
$script:Print = [regex]::new(
    '(?:^|[;&|{)]|\b(?:then|else|do)\b)\s*(?:[0-9]?>&[0-9]\s+)?(?:printf|echo)' +
    '(?:\s+(?:(?<text>"(?:[^"\\\r\n]|\\.)*"|''[^''\r\n]*'')|[0-9]?>&[0-9]|\$\{[^{}]*\}|' + $script:Expansion + '|[^\s"'';&|<>(){}$]+|\$)+)+')
$script:Message = 'A semicolon in {0}: write two sentences, or use a comma or a colon.'

function Get-StringText
{
    <#
    .SYNOPSIS
    The source of a PowerShell string expression as long as it is, without the code of an expandable string, such as $(...).
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]$Node
    )

    $text = $Node.Extent.Text.ToCharArray()
    if ($Node -is [System.Management.Automation.Language.ExpandableStringExpressionAst])
    {
        foreach ($nested in $Node.NestedExpressions)
        {
            for ($i = $nested.Extent.StartOffset; $i -lt $nested.Extent.EndOffset; $i++)
            {
                $text[$i - $Node.Extent.StartOffset] = ' '
            }
        }
    }

    return [string]::new($text)
}

function Test-StringNode
{
    <#
    .SYNOPSIS
    True for an expandable or a quoted string expression, and false for a bare word, a number and every other node.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [AllowNull()]
        [System.Management.Automation.Language.Ast]$Node
    )

    if ($Node -is [System.Management.Automation.Language.ExpandableStringExpressionAst])
    {
        return $true
    }

    return $Node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
    $Node.StringConstantType -ne [System.Management.Automation.Language.StringConstantType]::BareWord
}

function Get-MessageString
{
    <#
    .SYNOPSIS
    The strings that make up a message: the expression itself, the format of -f and both sides of +, also in parentheses.
    #>
    [OutputType([System.Management.Automation.Language.Ast])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]$Node
    )

    if ($Node -is [System.Management.Automation.Language.ParenExpressionAst])
    {
        if ($Node.Pipeline -is [System.Management.Automation.Language.PipelineAst] -and
            $Node.Pipeline.PipelineElements.Count -eq 1 -and
            $Node.Pipeline.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst])
        {
            Get-MessageString -Node $Node.Pipeline.PipelineElements[0].Expression
        }
    }
    elseif ($Node -is [System.Management.Automation.Language.BinaryExpressionAst])
    {
        if ($Node.Operator -in 'Format', 'Plus')
        {
            Get-MessageString -Node $Node.Left
        }
        if ($Node.Operator -eq 'Plus')
        {
            Get-MessageString -Node $Node.Right
        }
    }
    elseif (Test-StringNode $Node)
    {
        $Node
    }
}

function Get-CallString
{
    <#
    .SYNOPSIS
    The expandable and quoted strings of the arguments of a call, without those in the code of an expandable string.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.InvokeMemberExpressionAst]$Call
    )

    foreach ($argument in $Call.Arguments)
    {
        foreach ($node in $argument.FindAll({ param($n) Test-StringNode $n }, $true))
        {
            $parent = $node.Parent
            while ($parent -ne $Call -and
                $parent -isnot [System.Management.Automation.Language.ExpandableStringExpressionAst])
            {
                $parent = $parent.Parent
            }
            if ($parent -eq $Call)
            {
                $node
            }
        }
    }
}

function Get-PowerShellMessage
{
    <#
    .SYNOPSIS
    The messages of [XException]::new("..."), throw "...", Write-Error, Write-Warning, Write-Host, Write-Output, New-StepResult, the Write and WriteLine of [Console] and StringBuilder.AppendLine of a PowerShell file.
    .DESCRIPTION
    Each has Line, the line that it starts on, Text, its source without the code of an expandable string, and What it is.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput(($Lines -join "`n"), [ref]$tokens, [ref]$errors)
    $candidate = [System.Collections.Generic.List[object]]::new()

    foreach ($node in $ast.FindAll({
                param($n)
                $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -or
                $n -is [System.Management.Automation.Language.ThrowStatementAst] -or
                $n -is [System.Management.Automation.Language.CommandAst]
            }, $true))
    {
        if ($node -is [System.Management.Automation.Language.InvokeMemberExpressionAst])
        {
            $member = $node.Member.Extent.Text
            $isNew = $node.Static -and $member -eq 'new' -and
            $node.Expression -is [System.Management.Automation.Language.TypeExpressionAst] -and
            $node.Expression.TypeName.Name -cmatch 'Exception\z'
            $isAppend = -not $node.Static -and $member -eq 'AppendLine'
            $isConsole = $member -in 'Write', 'WriteLine' -and $script:Console.IsMatch($node.Expression.Extent.Text)
            if ($isNew)
            {
                # Every string of the call is read, because the message can follow other arguments
                foreach ($text in Get-CallString -Call $node)
                {
                    $candidate.Add(@{ Node = $text; What = 'the message of an exception' })
                }
            }
            elseif (($isAppend -or $isConsole) -and $node.Arguments)
            {
                foreach ($text in Get-MessageString -Node $node.Arguments[0])
                {
                    $candidate.Add(@{ Node = $text; What = 'a message' })
                }
            }
        }
        elseif ($node -is [System.Management.Automation.Language.ThrowStatementAst])
        {
            if ($node.Pipeline -is [System.Management.Automation.Language.PipelineAst] -and
                $node.Pipeline.PipelineElements.Count -eq 1 -and
                $node.Pipeline.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst])
            {
                foreach ($text in Get-MessageString -Node $node.Pipeline.PipelineElements[0].Expression)
                {
                    $candidate.Add(@{ Node = $text; What = 'the message of an exception' })
                }
            }
        }
        elseif ($node.GetCommandName() -in $script:MessageCommand)
        {
            foreach ($element in $node.CommandElements | Select-Object -Skip 1)
            {
                foreach ($text in Get-MessageString -Node $element)
                {
                    $candidate.Add(@{ Node = $text; What = 'a message' })
                }
            }
        }
    }

    # A string of two calls, as of a nested exception, counts once
    $seen = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($entry in $candidate)
    {
        if ($seen.Add($entry.Node.Extent.StartOffset))
        {
            [pscustomobject]@{
                Line = $entry.Node.Extent.StartLineNumber
                Text = Get-StringText -Node $entry.Node
                What = $entry.What
            }
        }
    }
}

function Get-HookMessage
{
    <#
    .SYNOPSIS
    The quoted strings that a hook prints with printf or echo, line by line, where a line that is a comment does not count, with the same properties as those of Get-PowerShellMessage.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        if ($Lines[$n].TrimStart() -cmatch '^#')
        {
            continue
        }

        foreach ($match in $script:Print.Matches($Lines[$n]))
        {
            foreach ($text in $match.Groups['text'].Captures)
            {
                # The code of a shell expansion, ${...} or $(...), does not count
                [pscustomobject]@{
                    Line = $n + 1
                    Text = [regex]::Replace($text.Value, '\$\{[^}]*\}|\$\([^)]*\)', '')
                    What = 'the message of a hook'
                }
            }
        }
    }
}

function Get-ScriptMessage
{
    <#
    .SYNOPSIS
    The messages of one script, chosen by its path: PowerShell and the hooks (a printf or an echo).
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, the line that the message starts on, Text, its source without the code of an expandable string, and What it is.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    if ($RelativePath -match '\.psm?1\z')
    {
        return Get-PowerShellMessage -Lines $Lines
    }
    if ($RelativePath -cmatch '^\.githooks/')
    {
        return Get-HookMessage -Lines $Lines
    }
}

function Find-ScriptUserTextFinding
{
    <#
    .SYNOPSIS
    The semicolons in the messages of one script, one finding on the line of the first semicolon of a message.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, which is empty, Line, Rule, Message and AlsoLine, which is 0.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    # The messages in one line of a hook are one finding
    $reported = -1
    foreach ($message in Get-ScriptMessage -Lines $Lines -RelativePath $RelativePath)
    {
        $index = $message.Text.IndexOf(';', [System.StringComparison]::Ordinal)
        if ($index -lt 0 -or ($message.What -eq 'the message of a hook' -and $message.Line -eq $reported))
        {
            continue
        }

        $reported = $message.Line
        $number = $message.Line + $message.Text.Substring(0, $index).Split("`n").Count - 1
        New-ConventionFinding -LineNumber $number -Rule 'user-text-semicolon' -Message ($script:Message -f $message.What)
    }
}

Export-ModuleMember -Function Find-ScriptUserTextFinding, Get-ScriptMessage
