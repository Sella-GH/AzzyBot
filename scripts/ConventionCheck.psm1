# The logic of scripts/Test-Conventions.ps1: the configuration of the rules, the rules per file and the run over the files that ConventionTarget.psm1 selects.
# The rules are those of the handbook that the compiler and the other checks cannot see.
# docs/500-operations/010-text-checks.md#the-conventions-check describes the rules, the waiver and the parameters.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'ConventionRepository.psm1')
Import-Module (Join-Path $PSScriptRoot 'ConventionTarget.psm1')
Import-Module (Join-Path $PSScriptRoot 'ConventionWaiver.psm1')
Import-Module (Join-Path $PSScriptRoot 'CommentText.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitBase.psm1')
Import-Module (Join-Path $PSScriptRoot 'LanguageFile.psm1')
Import-Module (Join-Path $PSScriptRoot 'PlanRationaleRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'UserTextSemicolonRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'CommentSemicolonRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'EditorconfigOverrideRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'EditorconfigReasonRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'DashRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'XmlRemarksRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'XmlParamRestatesRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'SentenceCaseRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'LinkFirstMentionRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'ProjectFileRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'ViewStyleRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')

$script:DefaultRule = @(
    'plan-rationale', 'user-text-semicolon', 'comment-semicolon', 'editorconfig-override', 'editorconfig-reason', 'dash')
$script:OptionalRule = @(
    'xml-remarks', 'xml-param-restates', 'sentence-case', 'link-first-mention', 'project-file', 'view-style')
$script:BuildFile = [regex]::new('\.(?:props|targets|csproj|proj)$', 'IgnoreCase')
$script:RuleId = $script:DefaultRule + $script:OptionalRule
# The rules of other checks, which a waiver may name too
$script:ForeignRule = @('british-spelling')

function Read-ConventionSetting
{
    <#
    .SYNOPSIS
    The settings of the conventions check from scripts/checks.json of the checkout: the optional rules that are on, the exempt paths of each rule and of *, the analyser sources and the names.
    .DESCRIPTION
    Rules holds the names, Exempt the matchers by rule, Diagnostics one matcher and Names the names that keep their capitals.
    An unknown rule in conventions.rules or conventions.exempt ends the run as a usage error.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $conventions = (Get-CheckConfiguration -Root $Root).Conventions
    foreach ($rule in $conventions.Rules)
    {
        if ($rule -cnotin $script:OptionalRule)
        {
            Stop-ConventionRun -Message "scripts/checks.json names the unknown optional rule $rule in conventions.rules: the optional rules are $($script:OptionalRule -join ', ')."
        }
    }

    $exempt = [System.Collections.Generic.Dictionary[string, regex[]]]::new([System.StringComparer]::Ordinal)
    foreach ($rule in $conventions.Exempt.Keys)
    {
        if ($rule -cne '*' -and $rule -cne 'waiver-reason' -and $rule -cnotin $script:RuleId)
        {
            Stop-ConventionRun -Message "scripts/checks.json names the unknown rule $rule in conventions.exempt: the rules are $($script:RuleId -join ', '), waiver-reason, or * for every rule."
        }
        $exempt[$rule] = [regex[]]@(New-PathGlobMatcher -Globs $conventions.Exempt[$rule] -DotSegment)
    }

    return [pscustomobject]@{
        Rules = $conventions.Rules
        Exempt = $exempt
        Diagnostics = [regex[]]@(New-PathGlobMatcher -Globs $conventions.Diagnostics -DotSegment)
        Names = $conventions.Names
    }
}

function Test-ConventionExempt
{
    <#
    .SYNOPSIS
    True for a path that is exempt from the rule, or from every rule.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Setting,

        [Parameter(Mandatory)]
        [string]$RelativePath,

        [string]$Rule = '*'
    )

    foreach ($key in @('*', $Rule))
    {
        if ($Setting.Exempt.ContainsKey($key) -and (Test-PathGlob -Matcher $Setting.Exempt[$key] -Path $RelativePath))
        {
            return $true
        }
    }

    return $false
}

function Find-ConventionFinding
{
    <#
    .SYNOPSIS
    The findings of one file on its changed lines, after the waivers.
    .DESCRIPTION
    ChangedLineNumbers is the set of changed line numbers, or $null when every line counts.
    Setting is the result of Read-ConventionSetting, RepositoryPaths the paths of Get-RepositoryPath as a set for the rule link-first-mention, and OwnBuildName the names of Get-OwnBuildName for the rule project-file.
    The rules read the whole file for their context and the result is cut to the changed lines.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$RelativePath,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [pscustomobject]$Setting,

        [AllowNull()]
        [System.Collections.Generic.HashSet[int]]$ChangedLineNumbers = $null,

        [AllowNull()]
        [System.Collections.Generic.HashSet[string]]$RepositoryPaths = $null,

        [AllowEmptyCollection()]
        [string[]]$OwnBuildName = @(),

        [switch]$Staged
    )

    $extension = [System.IO.Path]::GetExtension($RelativePath).ToLowerInvariant()
    $raw = [System.Collections.Generic.List[object]]::new()
    $commentExtension = Get-CommentExtension -RelativePath $RelativePath
    if ($commentExtension)
    {
        $raw.AddRange(@(Find-PlanRationaleFinding -Lines $Lines -Extension $commentExtension))
    }
    $verbatimName = @(Get-SourceVerbatimName -Root $Root -RelativePath $RelativePath -Staged:$Staged)
    $userText = @{
        Lines = $Lines
        RelativePath = $RelativePath
        Diagnostics = $Setting.Diagnostics
        VerbatimName = $verbatimName
    }
    $raw.AddRange(@(Find-UserTextSemicolonFinding @userText))
    $raw.AddRange(@(Find-CommentSemicolonFinding -Lines $Lines -RelativePath $RelativePath))
    $raw.AddRange(@(Find-EditorconfigOverrideFinding -Lines $Lines -RelativePath $RelativePath))
    $raw.AddRange(@(Find-EditorconfigReasonFinding -Lines $Lines -RelativePath $RelativePath))
    # The documentation check covers the dashes of Markdown
    if ($extension -ne '.md' -and -not (Test-DashExempt -RelativePath $RelativePath))
    {
        $raw.AddRange(@(Find-DashFinding -Lines $Lines))
    }
    if ($extension -eq '.cs' -and 'xml-remarks' -cin $Setting.Rules)
    {
        $raw.AddRange(@(Find-XmlRemarkFinding -Lines $Lines))
    }
    if ($extension -eq '.cs' -and 'xml-param-restates' -cin $Setting.Rules)
    {
        $raw.AddRange(@(Find-XmlParamFinding -Lines $Lines))
    }
    if ('sentence-case' -cin $Setting.Rules -and (Test-SentenceCaseFile -RelativePath $RelativePath))
    {
        $labelCheck = @{
            Lines = $Lines
            Extension = $extension
            VerbatimName = $verbatimName
            KeptName = $Setting.Names
        }
        $raw.AddRange(@(Find-SentenceCaseFinding @labelCheck))
    }
    if ('link-first-mention' -cin $Setting.Rules -and $extension -eq '.md' -and
        [System.IO.Path]::GetFileName($RelativePath) -ne 'CHANGELOG.md')
    {
        $linkCheck = @{ Lines = $Lines; Root = $Root; RelativePath = $RelativePath; RepositoryPaths = $RepositoryPaths }
        $raw.AddRange(@(Find-LinkFirstMentionFinding @linkCheck))
    }

    if ('project-file' -cin $Setting.Rules -and $script:BuildFile.IsMatch($RelativePath))
    {
        $raw.AddRange(@(Find-ProjectFileFinding -Lines $Lines -OwnName $OwnBuildName))
    }
    if ('view-style' -cin $Setting.Rules -and $extension -in '.xaml', '.axaml')
    {
        $raw.AddRange(@(Find-ViewStyleFinding -Lines $Lines -Extension $extension))
    }

    $waiver = @(Get-ConventionWaiver -Lines $Lines)
    $result = [System.Collections.Generic.List[object]]::new()
    foreach ($finding in $raw)
    {
        if (($null -ne $ChangedLineNumbers -and -not $ChangedLineNumbers.Contains($finding.Line)) -or
            (Test-ConventionExempt -Setting $Setting -RelativePath $RelativePath -Rule $finding.Rule))
        {
            continue
        }

        $waived = @{ Waiver = $waiver; Rule = $finding.Rule; LineNumber = $finding.Line; AlsoLine = $finding.AlsoLine }
        if (-not (Test-ConventionWaived @waived))
        {
            $finding.Path = $RelativePath
            $result.Add($finding)
        }
    }

    foreach ($entry in $waiver)
    {
        if (($null -ne $ChangedLineNumbers -and -not $ChangedLineNumbers.Contains($entry.Line)) -or
            (Test-ConventionExempt -Setting $Setting -RelativePath $RelativePath -Rule 'waiver-reason'))
        {
            continue
        }

        $known = $entry.Rule -in $script:RuleId -or $entry.Rule -in $script:ForeignRule
        if (-not $known -or -not $entry.HasReason)
        {
            $message = if ($known)
            {
                "The waiver of $($entry.Rule) needs a reason: write 'conventions-check: allow $($entry.Rule) - <reason>'."
            }
            else
            {
                "The waiver names the unknown rule $($entry.Rule): the rules are $(@($script:RuleId + $script:ForeignRule) -join ', ')."
            }
            $finding = New-ConventionFinding -LineNumber $entry.Line -Rule 'waiver-reason' -Message $message
            $finding.Path = $RelativePath
            $result.Add($finding)
        }
    }

    return @($result | Sort-Object { $_.Line }, { $_.Rule })
}

function Invoke-ConventionCheck
{
    <#
    .SYNOPSIS
    Checks the changed lines (or every line with -All) of a checkout and returns the result of the run.
    .DESCRIPTION
    Without Base the lines count that differ from origin/main, or from the local main in a repository without a remote.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Findings, each with Path, Line, Rule, Message and AlsoLine, and FileCount, the number of files read.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [string]$Path = (Get-Location).Path,

        [string]$Base = '',

        [switch]$Staged,

        [string[]]$File = @(),

        [switch]$All
    )

    $root = Resolve-ConventionRoot -Path $Path
    if (-not $Base)
    {
        $Base = (Resolve-GitBase -Path $root -Base 'main').Ref
    }
    $setting = Read-ConventionSetting -Root $root
    $repositoryPaths = $null
    if ('link-first-mention' -cin $setting.Rules)
    {
        $repositoryPaths = [System.Collections.Generic.HashSet[string]]::new(
            [string[]]@(Get-RepositoryPath -Root $root), [System.StringComparer]::Ordinal)
    }
    $ownBuildName = @()
    if ('project-file' -cin $setting.Rules)
    {
        $buildFiles = @(Get-ConventionFile -Root $root | Where-Object { $script:BuildFile.IsMatch($_) })
        $ownBuildName = foreach ($buildFile in $buildFiles)
        {
            $read = Read-ConventionLine -Root $root -RelativePath $buildFile -Staged:$Staged
            if ($null -ne $read)
            {
                Get-OwnBuildName -Lines $read.Line
            }
        }
    }
    $targets = Get-ConventionTarget -Root $root -Base $Base -Staged:$Staged -All:$All -File $File
    $findings = [System.Collections.Generic.List[object]]::new()
    $checked = 0
    foreach ($target in $targets)
    {
        if (Test-ConventionExempt -Setting $setting -RelativePath $target.Path)
        {
            continue
        }

        $read = Read-ConventionLine -Root $root -RelativePath $target.Path -Staged:$Staged
        if ($null -eq $read)
        {
            continue
        }

        $checked++
        $find = @{
            Root = $root
            RelativePath = $target.Path
            Lines = $read.Line
            Setting = $setting
            ChangedLineNumbers = $target.Changed
            RepositoryPaths = $repositoryPaths
            OwnBuildName = @($ownBuildName)
            Staged = $Staged
        }
        $findings.AddRange(@(Find-ConventionFinding @find))
    }

    $compare = {
        param($first, $second)
        $order = [string]::CompareOrdinal($first.Path, $second.Path)
        if ($order -eq 0)
        {
            $order = $first.Line.CompareTo($second.Line)
        }
        if ($order -eq 0)
        {
            $order = [string]::CompareOrdinal($first.Rule, $second.Rule)
        }

        return $order
    }
    $findings.Sort([System.Comparison[object]]$compare)

    return [pscustomobject]@{ Findings = $findings.ToArray(); FileCount = $checked }
}

function Format-ConventionFinding
{
    <#
    .SYNOPSIS
    A finding as "path:line: rule: message".
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Finding
    )

    return "$($Finding.Path):$($Finding.Line): $($Finding.Rule): $($Finding.Message)"
}

Export-ModuleMember -Function Invoke-ConventionCheck, Format-ConventionFinding
