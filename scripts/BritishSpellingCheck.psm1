# The logic of scripts/Test-BritishSpelling.ps1: the files that the run reads, the exceptions and the findings.
# docs/500-operations/200-spelling-check.md describes them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'BritishSpellingDictionary.psm1')
Import-Module (Join-Path $PSScriptRoot 'BritishSpellingExtract.psm1')
Import-Module (Join-Path $PSScriptRoot 'BritishSpellingName.psm1')
Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'ConventionRepository.psm1')
Import-Module (Join-Path $PSScriptRoot 'ConventionTarget.psm1')
Import-Module (Join-Path $PSScriptRoot 'ConventionWaiver.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitBase.psm1')
Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')

$script:Rule = 'british-spelling'
# What a build writes, what a tool generates and data of tests, which nobody words by hand
$script:GeneratedPath = @(
    'artifacts/**', 'tests/fixtures/**', '**/node_modules/**', '**/.nuxt/**', '**/.output/**', '**/bin/**',
    '**/obj/**', '**/Migrations/**', '**/*.g.cs', '**/*.Designer.cs')
# A licence, a notice and the code of conduct keep the wording of their authors: LICENSE.md, OFL.txt, THIRD-PARTY-NOTICES.md, ThirdPartyNotices.txt and every .txt in a folder of licences.
# In capitals only, because a page such as license.md is prose of the repository
$script:FixedWording = [regex]::new(
    '(?:^|/)(?:CODE_OF_CONDUCT\.md|(?:[^/]*-)?(?:LICEN[CS]ES?|NOTICES?|COPYING|OFL)(?:[-._][^/]*)?\.(?:md|txt))$' +
    '|(?:^|/)(?i:third[-_.]?party[-_.]?(?:notices?|licen[cs]es?))[^/]*\.(?:md|txt)$' +
    '|(?i:licen[cs]es)/(?:[^/]+/)*[^/]+\.txt$',
    'CultureInvariant')
# The code whose strings are read. A string of a resource file is always a text for people.
$script:CodeWithString = @('.cs', '.vue')
# An escape at the start of a word would hide the word from the search over the whole file
$script:Escape = [regex]::new('\\[a-z]|`[a-z]', 'CultureInvariant')

function Find-SpellingFinding
{
    <#
    .SYNOPSIS
    The American words in the prose of one file that no exception covers, by line.
    .DESCRIPTION
    A word is left out where it names something, on a line that its entry of the dictionary excludes, where AllowedWords holds it and under a waiver comment.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, Line, Word, Suggestion, the British word, and MayBeName.
    MayBeName is set for every string of code, because it can hold a name that another program reads, such as a header, alone or between other words.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        # The words that stay in this file, in any letter case
        [AllowNull()]
        [System.Collections.Generic.HashSet[string]]$AllowedWords
    )

    # Most files hold none of the words, and only those that do are taken apart
    $pattern = (Get-SpellingDictionary).Pattern
    $text = $Lines -join "`n"
    if (-not $pattern.IsMatch($text) -and -not $pattern.IsMatch($script:Escape.Replace($text, ' ')))
    {
        return
    }

    $extension = [System.IO.Path]::GetExtension($RelativePath).ToLowerInvariant()
    $waiver = @(Get-ConventionWaiver -Lines $Lines)
    $found = foreach ($span in Get-SpellingSpan -RelativePath $RelativePath -Lines $Lines)
    {
        if (-not $pattern.IsMatch($span.Text))
        {
            continue
        }

        $mayBeName = $extension -in $script:CodeWithString -and $span.Kind -eq 'string'
        foreach ($word in
            Find-SpellingWord -Text $span.Text -Extension $extension -Kind $span.Kind -Hyphenated:$span.Hyphenated)
        {
            if (($null -ne $AllowedWords -and $AllowedWords.Contains($word.Word)) -or
                (Test-SpellingName -Text $span.Text -Index $word.Index -Length $word.Length) -or
                ($word.Entry.ContainsKey('lineExcludePatterns') -and
                @($word.Entry['lineExcludePatterns'] |
                        Where-Object { $Lines[$span.Line - 1] -match $_ }).Count -gt 0) -or
                (Test-ConventionWaived -Waiver $waiver -Rule $script:Rule -LineNumber $span.Line))
            {
                continue
            }

            [pscustomobject]@{
                Path = $RelativePath
                Line = $span.Line
                Word = $word.Word
                Suggestion = $word.Suggestion
                MayBeName = $mayBeName
            }
        }
    }

    return $found | Sort-Object -Property Line -Stable
}

function Invoke-SpellingCheck
{
    <#
    .SYNOPSIS
    Checks every file of a checkout that differs from the base (or every file with -All), each as a whole, and returns the result of the run.
    .DESCRIPTION
    Without Base the files count that differ from origin/main, or from the local main in a repository without a remote.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Findings, those of Find-SpellingFinding, and FileCount, the number of files read.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [string]$Path = (Get-Location).Path,

        [string]$Base = '',

        [switch]$All
    )

    $root = Resolve-ConventionRoot -Path $Path
    if (-not $Base)
    {
        $Base = (Resolve-GitBase -Path $root -Base 'main').Ref
    }
    $setting = (Get-CheckConfiguration -Root $root).Spelling
    $excluded = [regex[]]@(New-PathGlobMatcher -Globs @($script:GeneratedPath + $setting.Exclude) -DotSegment)
    $allowances = @(foreach ($entry in $setting.Allow)
        {
            @{ Matcher = [regex[]]@(New-PathGlobMatcher -Globs $entry.Path -DotSegment); Words = $entry.Words }
        })

    $findings = [System.Collections.Generic.List[object]]::new()
    $checked = 0
    foreach ($target in Get-ConventionTarget -Root $root -Base $Base -All:$All -NoRenames)
    {
        if ((Test-PathGlob -Matcher $excluded -Path $target.Path) -or $script:FixedWording.IsMatch($target.Path) -or
            -not (Get-SpellingFileKind -RelativePath $target.Path))
        {
            continue
        }

        $read = Read-ConventionLine -Root $root -RelativePath $target.Path
        if ($null -eq $read)
        {
            continue
        }

        $allowed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($allowance in $allowances)
        {
            if (Test-PathGlob -Matcher $allowance.Matcher -Path $target.Path)
            {
                $allowed.UnionWith([string[]]$allowance.Words)
            }
        }

        $checked++
        foreach ($finding in Find-SpellingFinding -RelativePath $target.Path -Lines $read.Line -AllowedWords $allowed)
        {
            $findings.Add($finding)
        }
    }

    return [pscustomobject]@{ Findings = $findings.ToArray(); FileCount = $checked }
}

function Format-SpellingFinding
{
    <#
    .SYNOPSIS
    A finding as "path:line: british-spelling: 'word' is American, write 'word'".
    .DESCRIPTION
    A word that may be a name gets the warning in place of a word to write, because a changed name breaks the code that reads it.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Finding
    )

    if ($Finding.MayBeName)
    {
        return "$($Finding.Path):$($Finding.Line): $($script:Rule): '$($Finding.Word)' is American. Never change a name that code or another program reads, such as a header, a tag or a folder: waive it with its reason. Write '$($Finding.Suggestion)' only in a text for people"
    }

    return "$($Finding.Path):$($Finding.Line): $($script:Rule): '$($Finding.Word)' is American, write '$($Finding.Suggestion)'"
}

Export-ModuleMember -Function Find-SpellingFinding, Invoke-SpellingCheck, Format-SpellingFinding
