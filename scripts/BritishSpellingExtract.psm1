# Which files the British spelling check reads, and which extractor reads the prose of each.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'BritishSpellingCode.psm1')
Import-Module (Join-Path $PSScriptRoot 'BritishSpellingMarkdown.psm1')
Import-Module (Join-Path $PSScriptRoot 'BritishSpellingMarkup.psm1')
Import-Module (Join-Path $PSScriptRoot 'BritishSpellingSpan.psm1')
Import-Module (Join-Path $PSScriptRoot 'BritishSpellingVue.psm1')
Import-Module (Join-Path $PSScriptRoot 'CommentText.psm1')

# Only the message files of British English are prose: en.json or en-gb.json below a folder locales, and the resources of a folder en or en-gb or with the suffix .en-gb.
# A .resx file without a language is the English source, so it counts too.
# Every other language is no English, and en-us is American on purpose
$script:MessageFile = [regex]::new('(?:^|/)locales/(?:[^/]+/)*en(?:[-_]gb)?\.json$', 'IgnoreCase, CultureInvariant')
$script:ResourceFile = [regex]::new('(?:(?:^|/)en(?:[-_]gb)?/[^/]+|\.en(?:[-_]gb)?)\.resw$', 'IgnoreCase, CultureInvariant')
$script:SourceText = [regex]::new('(?:(?<!\.[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*)|\.en(?:-[Gg][Bb])?)\.resx$', 'CultureInvariant')

function Get-SpellingFileKind
{
    <#
    .SYNOPSIS
    How the check reads a file: markdown, text, component, message, resource, csharp or code, or $null for a file that holds no prose that it reads.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    switch ([System.IO.Path]::GetExtension($RelativePath).ToLowerInvariant())
    {
        '.md' { return 'markdown' }
        '.txt' { return 'text' }
        '.vue' { return 'component' }
        '.cs' { return 'csharp' }
        '.json' { if ($script:MessageFile.IsMatch($RelativePath)) { return 'message' } }
        '.resw' { if ($script:ResourceFile.IsMatch($RelativePath)) { return 'resource' } }
    }
    if (Get-CommentExtension -RelativePath $RelativePath)
    {
        return 'code'
    }

    return $null
}

function Get-SpellingSpan
{
    <#
    .SYNOPSIS
    The spans of the prose of a file that Get-SpellingFileKind names.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Text, Kind and Hyphenated.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    switch (Get-SpellingFileKind -RelativePath $RelativePath)
    {
        'markdown' { Get-MarkdownSpellingSpan -RelativePath $RelativePath -Lines $Lines }
        'text' { New-SpellingSpan -Text ($Lines -join "`n") -LineNumber 1 -Kind text }
        'component' { Get-VueSpellingSpan -Lines $Lines }
        'message' { Get-MessageFileSpellingSpan -Lines $Lines }
        'resource' { Get-ResourceSpellingSpan -Lines $Lines }
        'csharp' { Get-CSharpSpellingSpan -Lines $Lines }
        'code'
        {
            $extension = Get-CommentExtension -RelativePath $RelativePath
            Get-CodeSpellingSpan -RelativePath $RelativePath -Lines $Lines -Extension $extension
            if ($extension -in '.xaml', '.axaml')
            {
                Get-ViewSpellingSpan -Lines $Lines
            }
            elseif ($script:SourceText.IsMatch($RelativePath))
            {
                Get-ResourceSpellingSpan -Lines $Lines
            }
        }
    }
}

Export-ModuleMember -Function Get-SpellingFileKind, Get-SpellingSpan
