# A text of a website for the rule sentence-case, with the line of each word.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CSharpCodeView.psm1')

function New-SiteLabel
{
    <#
    .SYNOPSIS
    A text of a website, put together from its parts, with the line of each word.
    .DESCRIPTION
    OpenStart says that the text may continue another one, so a small letter at its start proves nothing.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name, Text, Word, the Index and the Line of each word, AlsoLine and OpenStart.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'It returns an object and changes nothing')]
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [object[]]$TextPart,

        [Parameter(Mandatory)]
        [int[]]$LineStart,

        [int]$AlsoLine = 0,

        [switch]$OpenStart
    )

    $text = [System.Text.StringBuilder]::new()
    $words = [System.Collections.Generic.List[object]]::new()
    foreach ($piece in $TextPart)
    {
        foreach ($token in [regex]::Matches($piece.Text, '\s+|\S+'))
        {
            # A protected space on its own is white space too, and no word
            $word = [System.Net.WebUtility]::HtmlDecode($token.Value)
            if ([string]::IsNullOrWhiteSpace($word))
            {
                if ($text.Length -gt 0 -and $text[$text.Length - 1] -ne ' ')
                {
                    $null = $text.Append(' ')
                }
                continue
            }

            $line = Get-LineNumber -LineStart $LineStart -Offset ($piece.Position + $token.Index)
            $words.Add([pscustomobject]@{ Index = $text.Length; Line = $line })
            $null = $text.Append($word)
        }
    }

    return [pscustomobject]@{
        Name = $Name
        Text = $text.ToString().TrimEnd()
        Word = $words.ToArray()
        AlsoLine = $AlsoLine
        OpenStart = [bool]$OpenStart
    }
}

Export-ModuleMember -Function 'New-SiteLabel'
