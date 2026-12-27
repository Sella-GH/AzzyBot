# The rules of our own for the characters of a script, the patterns in it and its comparisons of texts.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

function Find-AvoidTypographicQuoteFinding
{
    <#
    .SYNOPSIS
    The typographic quotation marks, the first of each line.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $line = 0
    foreach ($match in [regex]::Matches($Context.Text, '[\u2018-\u201E]'))
    {
        $extent = Get-PowerShellRuleExtent -Context $Context -Offset $match.Index
        if ($extent.StartLineNumber -ne $line)
        {
            $line = $extent.StartLineNumber
            New-PowerShellRuleFinding -Extent $extent -Message 'Use a straight quotation mark, or write the character by its number such as [char]0x2019, because PowerShell reads it as the end of a text.'
        }
    }
}

function Find-AvoidLineContinuationFinding
{
    <#
    .SYNOPSIS
    The backticks that continue a line.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($token in $Context.Token)
    {
        if ($token.Kind -eq 'LineContinuation')
        {
            New-PowerShellRuleFinding -Extent $token.Extent -Message 'Break the line after a pipe, an operator or an open bracket, or splat the parameters, instead of ending it with a backtick.'
        }
    }
}

function Find-UseStrictPatternFinding
{
    <#
    .SYNOPSIS
    The patterns of ValidatePattern that let more through than they seem to.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($attribute in Get-PowerShellRuleNode -Context $Context -Type AttributeAst)
    {
        if ($attribute.TypeName.FullName -notmatch
            '^(System\.Management\.Automation\.)?ValidatePattern(Attribute)?\z' -or
            $attribute.PositionalArguments.Count -eq 0 -or
            $attribute.PositionalArguments[0] -isnot [System.Management.Automation.Language.StringConstantExpressionAst])
        {
            continue
        }
        $pattern = $attribute.PositionalArguments[0].Value
        # An even number of backslashes in front leaves the character its meaning
        if ($pattern -cmatch '(?<!\\)(\\\\)*(\$\z|\\[dw])')
        {
            New-PowerShellRuleFinding -Extent $attribute.PositionalArguments[0].Extent -Message 'End the pattern with \z instead of $, and write [0-9] and [A-Za-z0-9_] instead of \d and \w, which also take a last line break and other scripts.'
        }
    }
}

function Find-AvoidTextMethodFinding
{
    <#
    .SYNOPSIS
    The calls of StartsWith and EndsWith.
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

    $message = 'Write -cmatch ''^abc'' or -cmatch ''abc\z'' instead of StartsWith or EndsWith, or -match where the case does not count, and put a variable through [regex]::Escape(). A method without a named comparison passes an invisible character.'
    foreach ($call in Get-PowerShellRuleNode -Context $Context -Type InvokeMemberExpressionAst)
    {
        if ("$($call.Member)" -in 'StartsWith', 'EndsWith')
        {
            New-PowerShellRuleFinding -Extent $call.Extent -Message $message
        }
    }
}

function Find-UseShortLineFinding
{
    <#
    .SYNOPSIS
    The lines of a script or a module with code behind column 120.
    .DESCRIPTION
    A file of the tests has no limit, because its long names and expected texts would only be broken up.
    A comment may go on, and so may one text with nothing but closing brackets, commas and semicolons behind it, because a break would tear it apart.
    An opening brace or a pipe that ends the line may stand behind it too, because it has to stay on that line.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    if (Test-PowerShellRuleTestFile -Path $Context.Path)
    {
        return
    }

    $code = @{}
    $first = @{}
    for ($index = 0; $index -lt $Context.Token.Count; $index++)
    {
        $token = $Context.Token[$index]
        $extent = $token.Extent
        if ($token.Kind -in 'LCurly', 'Pipe' -and $Context.Token[$index + 1].Kind -eq 'NewLine')
        {
            continue
        }
        $isText = $token -is [System.Management.Automation.Language.StringToken] -and $token.Kind -ne 'Generic'
        # A text over several lines ends on its last one, where code can follow it
        if ($extent.EndColumnNumber -le 121 -or
            $token.Kind -in 'NewLine', 'EndOfInput', 'Comment', 'RParen', 'RCurly', 'RBracket', 'Comma', 'Semi')
        {
            continue
        }
        $line = $extent.EndLineNumber
        if (-not $first.ContainsKey($line))
        {
            $first[$line] = $extent
        }
        $code[$line] = [int]$code[$line] + $(if ($isText) { 1 } else { 2 })
    }
    foreach ($line in $first.Keys | Sort-Object)
    {
        if ($code[$line] -gt 1)
        {
            New-PowerShellRuleFinding -Extent $first[$line] -Message 'Break the line after a pipe, an operator or an open bracket, or put the parameters into a hashtable, so that no code stands behind column 120. A comment and one text at the end may go on.'
        }
    }
}

Export-ModuleMember -Function Find-UseShortLineFinding, Find-AvoidTextMethodFinding,
Find-AvoidTypographicQuoteFinding, Find-AvoidLineContinuationFinding, Find-UseStrictPatternFinding
