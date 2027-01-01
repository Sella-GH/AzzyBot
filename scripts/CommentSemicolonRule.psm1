# The rule comment-semicolon: a comment, an XML documentation and the reason of a suppression have no semicolon.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'CommentText.psm1')
Import-Module (Join-Path $PSScriptRoot 'CSharpCodeView.psm1')

$script:SuppressionReason = [regex]::new('\bJustification\s*=\s*(?=(?:\$@|@\$?|\$*)")')
$script:Joined = [regex]::new('\G\s*\+\s*')
# What a semicolon may be in a comment: the entity of a character, the code of a code element or a backtick span, and the value of an example, which is copied from the API
$script:Exception = [regex]::new(
    '&(?:[A-Za-z]\w*|#\d+|#[xX][0-9A-Fa-f]+);|<c(?:\s[^>]*)?>[\s\S]*?</c>|<code(?:\s[^>]*)?>[\s\S]*?</code>|<example>[\s\S]*?</example>|(?<!`)(?<ticks>`+)(?!`)[^\r\n]*?(?<!`)\k<ticks>(?!`)',
    'IgnoreCase')

function Get-CommentView
{
    <#
    .SYNOPSIS
    The comments of a file alone, on their lines (C# also at their offsets in the text), or $null when the rule does not read the file.
    .DESCRIPTION
    Code and strings are blanked out, and so are the entities and the code elements, so that a semicolon in the view is a semicolon of a comment.
    #>
    [OutputType([hashtable])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    $extension = Get-CommentExtension -RelativePath $RelativePath
    if ($null -eq $extension)
    {
        return $null
    }

    $text = $Lines -join "`n"
    if ($extension -eq '.cs')
    {
        $view = Get-CodeView -Text $text
        return @{ Text = $text; Comment = $view.Comment; Code = $view }
    }

    # A #Requires or a #! line is code for PowerShell and the shell, not a comment
    $comment = @(Get-CommentText -Lines $Lines -Extension $extension)
    $kept = [string[]]::new($Lines.Count)
    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        if ($comment[$n] -and $Lines[$n] -notmatch '^\s*#(?:requires\b|!)')
        {
            $kept[$n] = $comment[$n]
        }
    }

    return @{ Text = $text; Comment = ($kept -join "`n"); Code = $null }
}

function Clear-CommentException
{
    <#
    .SYNOPSIS
    A text without the entities and the code elements, as long as the original.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Comment
    )

    return $script:Exception.Replace($Comment, { param($m) [regex]::Replace($m.Value, '[^\n]', ' ') })
}

function Get-SuppressionSemicolonLine
{
    <#
    .SYNOPSIS
    The numbers of the lines that hold the first semicolon of a Justification of a suppression, in a C# file or a PowerShell script.
    #>
    [OutputType([int[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$View,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Extension
    )

    if ($null -ne $View.Code)
    {
        $code = $View.Code
        [int[]]$lineStart = @(Get-LineStart -Lines $Lines)
        foreach ($match in $script:SuppressionReason.Matches($code.Text))
        {
            $offset = $match.Index + $match.Length
            # A reason can be several literals that a + joins
            while ($code.Strings.ContainsKey($offset))
            {
                $token = $code.Strings[$offset]
                $semicolon = @(Get-SemicolonOffset -Token $token)
                if ($semicolon.Count -gt 0)
                {
                    Get-LineNumber -LineStart $lineStart -Offset ($offset + $semicolon[0])
                    break
                }
                $offset += $token.Length
                $offset += $script:Joined.Match($code.Text, $offset).Length
            }
        }
        return
    }

    if ($Extension -notin '.ps1', '.psm1' -or
        -not $View.Text.Contains('SuppressMessage', [System.StringComparison]::OrdinalIgnoreCase))
    {
        return
    }
    $tokens = $null
    $errors = $null
    # The parser ends a line at a lone carriage return, which would shift the line numbers
    $ast = [System.Management.Automation.Language.Parser]::ParseInput(
        $View.Text.Replace("`r", ' '), [ref]$tokens, [ref]$errors)
    $attributes = $ast.FindAll({
            param($n)
            $n -is [System.Management.Automation.Language.AttributeAst] -and
            $n.TypeName.Name -match '(?:^|\.)SuppressMessage(?:Attribute)?$'
        }, $true)
    foreach ($attribute in $attributes)
    {
        foreach ($argument in $attribute.NamedArguments)
        {
            if ($argument.ArgumentName -ne 'Justification')
            {
                continue
            }
            $value = $argument.Argument.Extent.Text
            $semicolon = $value.IndexOf(';', [System.StringComparison]::Ordinal)
            if ($semicolon -ge 0)
            {
                $argument.Argument.Extent.StartLineNumber + $value.Substring(0, $semicolon).Split("`n").Count - 1
            }
        }
    }
}

function Find-CommentSemicolonFinding
{
    <#
    .SYNOPSIS
    The semicolons in the comments of one file, chosen by its path, and in the Justification of a suppression in a C# file or a PowerShell script.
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

    $found = [System.Collections.Generic.List[object]]::new()
    $view = Get-CommentView -Lines $Lines -RelativePath $RelativePath
    if ($null -eq $view)
    {
        return @()
    }

    # The comment view of a file that is not C# is the comment text of each line, so its offsets are not the offsets of the text, only its line feeds are
    $comment = Clear-CommentException -Comment $view.Comment
    $number = 1
    $reported = -1
    foreach ($character in $comment.ToCharArray())
    {
        if ($character -eq "`n")
        {
            $number++
        }
        elseif ($character -eq ';' -and $number -ne $reported)
        {
            $reported = $number
            $found.Add((New-ConventionFinding -LineNumber $number -Rule 'comment-semicolon' -Message 'A semicolon in a comment: write two sentences, or use a comma or a colon.'))
        }
    }

    $extension = Get-CommentExtension -RelativePath $RelativePath
    foreach ($number in Get-SuppressionSemicolonLine -View $view -Lines $Lines -Extension $extension)
    {
        $found.Add((New-ConventionFinding -LineNumber $number -Rule 'comment-semicolon' -Message 'A semicolon in the reason of a suppression: write two sentences, or use a comma or a colon.'))
    }

    return $found.ToArray()
}

Export-ModuleMember -Function Find-CommentSemicolonFinding, Clear-CommentException
