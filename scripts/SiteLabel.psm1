# The English texts of a website for the rule sentence-case: the components of Vue, the pages of HTML and the language files.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CSharpCodeView.psm1')
Import-Module (Join-Path $PSScriptRoot 'LanguageFile.psm1')
Import-Module (Join-Path $PSScriptRoot 'SiteMarkup.psm1')
Import-Module (Join-Path $PSScriptRoot 'SiteText.psm1')

function Get-JsonLabel
{
    <#
    .SYNOPSIS
    The texts of a language file. A key is a name for the code, so each text counts.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [int[]]$LineStart
    )

    foreach ($entry in Get-LanguageText -Lines $Lines -Extension '.json')
    {
        $part = $entry.Part[0]
        # A text can be a part of another one, which puts it into its middle
        $text = @{
            Name = $entry.Name ? $entry.Name : 'A text'
            TextPart = @{ Text = $part.Text; Position = $LineStart[$part.Line - 1] }
            LineStart = $LineStart
            OpenStart = $true
        }
        New-SiteLabel @text
    }
}

function Test-SiteFile
{
    <#
    .SYNOPSIS
    Whether a file holds English texts of a website: a component of Vue, a page of HTML or an English language file.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    $isMarkup = [System.IO.Path]::GetExtension($RelativePath) -in '.vue', '.html', '.htm'

    return $isMarkup -or ($RelativePath -match '\.json\z' -and (Test-LanguageFile -RelativePath $RelativePath))
}

function Get-SiteLabel
{
    <#
    .SYNOPSIS
    The texts of a file of a website.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name, what shows the text, Text, Word, the Index and the Line of each word, AlsoLine, the line of the tag or 0, and OpenStart, whether the text may continue another one.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Extension
    )

    if ($Lines.Count -eq 0)
    {
        return @()
    }

    $lineStart = [int[]]@(Get-LineStart -Lines $Lines)
    $labels = if ($Extension -eq '.json')
    {
        Get-JsonLabel -Lines $Lines -LineStart $lineStart
    }
    else
    {
        Get-MarkupLabel -Markup ($Lines -join "`n") -LineStart $lineStart -IsPage:($Extension -ne '.vue')
    }

    return @($labels | Where-Object { $_.Word.Count -gt 0 })
}

Export-ModuleMember -Function 'Get-SiteLabel', 'Test-SiteFile'
