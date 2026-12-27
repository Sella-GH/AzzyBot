# The text of an XML file for the rules that look for elements which may span several lines.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-MarkupText
{
    <#
    .SYNOPSIS
    The lines of an XML file as one text, in which spaces stand for every comment, so that a rule reads no comment and each position keeps its line.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    return [regex]::Replace(($Lines -join "`n"), '(?s)<!--.*?(?:-->|\z)', { $args[0].Value -replace '[^\n]', ' ' })
}

function Get-MarkupLine
{
    <#
    .SYNOPSIS
    The number of the line that holds a position of the text from Get-MarkupText.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory)]
        [int]$Position
    )

    return $Text.Substring(0, $Position).Split("`n").Count
}

Export-ModuleMember -Function Get-MarkupText, Get-MarkupLine
