# The rule dash: no em dash and no en dash, except in licence texts and in the message files of the locales that need them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')

$script:EmDash = [string][char]0x2014
$script:EnDash = [string][char]0x2013
# A language with its region or script, so that a folder such as uk-holidays is no locale
$script:Locale = '(?:ru|uk|zh)(?:[-_](?:[a-z]{2}|[0-9]{3}|Cyrl|Latn|Hans|Hant))*'
$script:MessageExtension = @(
    '.resw', '.resx', '.json', '.po', '.xlf', '.xliff', '.yml', '.yaml', '.properties', '.strings', '.ftl', '.arb')
# A licence text keeps the wording of its authors: every .txt below a folder of licences, as the spelling check leaves it out
$script:LicenceText = 'licen[cs]es/(?:[^/]+/)*[^/]+\.txt$'

function Test-DashExempt
{
    <#
    .SYNOPSIS
    True for a licence text, and for a message file of a locale that needs the dashes (Russian, Ukrainian, Chinese).
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    if ($RelativePath -match $script:LicenceText)
    {
        return $true
    }
    if ([System.IO.Path]::GetExtension($RelativePath) -notin $script:MessageExtension)
    {
        return $false
    }

    $segment = $RelativePath.Split('/')
    for ($i = 0; $i -lt ($segment.Count - 1); $i++)
    {
        if ($segment[$i] -match "^$script:Locale\z")
        {
            return $true
        }
    }

    return $segment[-1] -match "(?:^|[._])$script:Locale\.[^.]+$"
}

function Find-DashFinding
{
    <#
    .SYNOPSIS
    The lines that hold an em dash (U+2014) or an en dash (U+2013), one finding per line.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, which is empty, Line, Rule, Message and AlsoLine, which is 0.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $found = [System.Collections.Generic.List[object]]::new()
    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        $message = if ($Lines[$n].Contains($script:EmDash))
        {
            'An em dash (U+2014): use a full stop, a colon, a comma or parentheses instead (a hyphen with a space on each side in a page title).'
        }
        elseif ($Lines[$n].Contains($script:EnDash))
        {
            'An en dash (U+2013): write a range with "to", and join parts of a sentence with a full stop, a colon, a comma or parentheses.'
        }
        if ($message)
        {
            $found.Add((New-ConventionFinding -LineNumber ($n + 1) -Rule 'dash' -Message $message))
        }
    }

    return $found.ToArray()
}

Export-ModuleMember -Function Find-DashFinding, Test-DashExempt
