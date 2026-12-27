# The rule user-text-semicolon in the English language files of an interface.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CommentSemicolonRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LanguageFile.psm1')

# A tag inside a text, whose attributes can hold a style with semicolons
$script:Tag = [regex]::new('</?[A-Za-z][^<>]*>')

function Find-LanguageUserTextFinding
{
    <#
    .SYNOPSIS
    The semicolons in the texts of an English language file, one finding for each line of a text.
    .DESCRIPTION
    A semicolon of an entity, of code or of a tag inside a text is none of the sentence.
    A text that a comment no-translate keeps, or whose name is in VerbatimName, is not reported.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, which is empty, Line, Rule, Message and AlsoLine, the line where the entry starts or 0.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Extension,

        [AllowEmptyCollection()]
        [string[]]$VerbatimName = @()
    )

    foreach ($entry in Get-LanguageText -Lines $Lines -Extension $Extension)
    {
        if ($entry.KeepsForm -or $VerbatimName -ccontains $entry.Name)
        {
            continue
        }
        # The whole text at once, because a code element or a tag can span its lines. Every step keeps the length
        $partText = @(foreach ($part in $entry.Part) { $part.Text })
        $text = Clear-CommentException -Comment ($partText -join "`n")
        $text = $script:Tag.Replace($text, { param($m) [string]::new(' ', $m.Length) })
        $offset = 0
        foreach ($part in $entry.Part)
        {
            $line = $text.Substring($offset, $part.Text.Length)
            $offset += $part.Text.Length + 1
            if (-not $line.Contains(';'))
            {
                continue
            }
            $semicolon = @{
                LineNumber = $part.Line
                AlsoLine = $entry.AlsoLine
                Rule = 'user-text-semicolon'
                Message = "A semicolon in the text $($entry.Name): write two sentences, or use a comma or a colon."
            }
            New-ConventionFinding @semicolon
        }
    }
}

Export-ModuleMember -Function Find-LanguageUserTextFinding
