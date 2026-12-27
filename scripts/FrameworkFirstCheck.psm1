# The framework-first check: a pull request that changes code names what was checked before new code was written, the repository included.
# The rule is in docs/000-handbook/010-working-rules.md (framework first), and scripts/Test-FrameworkFirst.ps1 is the command line.
#
# Two forms of a line are accepted, in any letter case, outside fenced code and HTML comments:
#   Framework first: checked <what> - <why none fits or what is used>
#   Framework first: none needed - <reason>
# The first form also names the search of the repository with the word "repository" or the words "framework first" after "checked".
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PullRequestCheck.psm1')
Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')
Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')
Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')

$script:Name = 'framework-first-check'
$script:Forms = 'Framework first: checked <what, and what the search of the repository found> - <why none fits or what is used>" or "Framework first: none needed - <reason>'
$script:Rule = 'docs/000-handbook/010-working-rules.md'
$script:Shown = 5

$script:Option = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'
$script:Label = [regex]::new('^\s*(?:[-*+]\s+)?framework first\s*:(.*)\z', $script:Option)
$script:Checked = [regex]::new('^checked\b(.*)\z', $script:Option)
$script:NoneNeeded = [regex]::new('^none needed\s*(?:[\u2013\u2014:-]|\z)(.*)\z', $script:Option)
$script:Lead = [regex]::new('^[\s:\u2013\u2014-]+')
# Between "what" and "why" of the first form: an en or em dash, or a hyphen with space around it
$script:Separator = [regex]::new('\s*[\u2013\u2014]\s*|\s+-\s+')
$script:RepositorySearch = [regex]::new('\brepository\b|\bframework first\b', $script:Option)

$script:Problem = @{
    'no text' = 'has no text after it'
    'no reason' = 'names no reason after a hyphen: why none fits, or what is used'
    'placeholder' = 'holds a placeholder instead of what was checked or why none is needed'
    'no repository search' = 'does not name the search of the repository (framework first: use a helper or test helper the repository already has before a new one)'
    'neither form' = 'is in neither accepted form'
}

function Get-FrameworkFirstVerdict
{
    <#
    .SYNOPSIS
    Judges the text after the label of one line, as Ok and Problem.
    .DESCRIPTION
    Problem is 'neither form' (the text starts with neither "checked" nor "none needed"), 'no text' (nothing follows),
    'no reason' (the first form has no separator, or nothing after it), 'placeholder' (a hint or filler instead of text)
    or 'no repository search' (the first form does not name the search of the repository).
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Rest
    )

    $text = $Rest.Trim()
    $checked = $script:Checked.Match($text)
    if ($checked.Success)
    {
        $body = $script:Lead.Replace($checked.Groups[1].Value, '')
        if ($body -eq '')
        {
            return [pscustomobject]@{ Ok = $false; Problem = 'no text' }
        }
        $separator = $script:Separator.Match($body)
        if (-not $separator.Success)
        {
            return [pscustomobject]@{ Ok = $false; Problem = 'no reason' }
        }
        $what = $body.Substring(0, $separator.Index)
        $why = $body.Substring($separator.Index + $separator.Length)
        if ($why.Trim() -eq '')
        {
            return [pscustomobject]@{ Ok = $false; Problem = 'no reason' }
        }
        if (-not (Test-PullRequestCheckText -Text $what) -or -not (Test-PullRequestCheckText -Text $why))
        {
            return [pscustomobject]@{ Ok = $false; Problem = 'placeholder' }
        }
        if (-not $script:RepositorySearch.IsMatch($body))
        {
            return [pscustomobject]@{ Ok = $false; Problem = 'no repository search' }
        }
        return [pscustomobject]@{ Ok = $true; Problem = $null }
    }

    $none = $script:NoneNeeded.Match($text)
    if ($none.Success)
    {
        $reason = $none.Groups[1].Value.Trim()
        if ($reason -eq '')
        {
            return [pscustomobject]@{ Ok = $false; Problem = 'no text' }
        }
        if (-not (Test-PullRequestCheckText -Text $reason))
        {
            return [pscustomobject]@{ Ok = $false; Problem = 'placeholder' }
        }
        return [pscustomobject]@{ Ok = $true; Problem = $null }
    }

    return [pscustomobject]@{ Ok = $false; Problem = 'neither form' }
}

function Find-FrameworkFirstLine
{
    <#
    .SYNOPSIS
    Every "Framework first:" line of the pull request text.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line (from 1), Text, Ok and Problem, why the line is not good, or $null.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Body
    )

    foreach ($line in Get-MarkdownProseLine -Text $Body -CutComment)
    {
        $label = $script:Label.Match($line.Text)
        if (-not $label.Success)
        {
            continue
        }
        $verdict = Get-FrameworkFirstVerdict -Rest $label.Groups[1].Value
        [pscustomobject]@{ Line = $line.Number; Text = $line.Text.Trim(); Ok = $verdict.Ok; Problem = $verdict.Problem }
    }
}

function Get-FrameworkFirstChangedPath
{
    <#
    .SYNOPSIS
    The paths of the output of git diff --name-status -M -z, unique and in ordinal order.
    .DESCRIPTION
    A rename or a copy names both paths, so a file moved out of the code paths counts too.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Output
    )

    $paths = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($entry in ConvertFrom-PullRequestCheckNameStatus -Output $Output)
    {
        foreach ($path in $entry.Path)
        {
            $null = $paths.Add($path)
        }
    }

    return [string[]]@($paths)
}

function Select-FrameworkFirstCodeFile
{
    <#
    .SYNOPSIS
    The paths that match one of the globs of the configuration.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Paths,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Globs
    )

    if ($Globs.Count -eq 0)
    {
        return [string[]]@()
    }
    $matcher = [regex[]]@(New-PathGlobMatcher -Globs $Globs -DotSegment)
    return [string[]]@($Paths | Where-Object { Test-PathGlob -Matcher $matcher -Path $_ })
}

function Get-FrameworkFirstCodeGlob
{
    <#
    .SYNOPSIS
    The globs of the paths that count as code, from frameworkFirst.code of the configuration of the repository.
    .DESCRIPTION
    A configuration that cannot be used throws the error of New-PullRequestCheckError.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    try
    {
        return [string[]]@((Get-CheckConfiguration -Root $Root).FrameworkFirst.Code)
    }
    catch [System.IO.InvalidDataException]
    {
        throw (New-PullRequestCheckError $_.Exception.Message -InnerException $_.Exception)
    }
}

function Find-FrameworkFirstProblem
{
    <#
    .SYNOPSIS
    The findings of a pull request that changes the code files with this text.
    .DESCRIPTION
    None without a code file or with one good line, one for a text without the line, and else one per line that is not good.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Where and Message.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$File,

        [AllowEmptyString()]
        [string]$Body = ''
    )

    if ($File.Count -eq 0)
    {
        return
    }
    $lines = @(Find-FrameworkFirstLine -Body $Body)
    if (@($lines | Where-Object Ok).Count -gt 0)
    {
        return
    }
    if ($lines.Count -eq 0)
    {
        $shown = ($File | Select-Object -First $script:Shown) -join ', '
        $more = if ($File.Count -gt $script:Shown) { " and $($File.Count - $script:Shown) more" } else { '' }
        return [pscustomobject]@{ Where = 'pull request text'; Message = "the pull request changes code ($shown$more) but its text has no `"Framework first:`" line. Add one: `"$script:Forms`" ($script:Rule)" }
    }

    foreach ($line in $lines)
    {
        [pscustomobject]@{ Where = "pull request text, line $($line.Line)"; Message = "the `"Framework first:`" line $($script:Problem[$line.Problem]): $(Format-PullRequestCheckQuote -Text $line.Text). Write `"$script:Forms`" ($script:Rule)" }
    }
}

function Invoke-FrameworkFirstCheck
{
    <#
    .SYNOPSIS
    The framework-first check with the flags of scripts/Test-FrameworkFirst.ps1, as the result of Invoke-PullRequestCheck.
    .DESCRIPTION
    The configuration is that of the root of the checked repository.
    The changed files are those of git diff <base>...<head>: what the head changed since it left the base.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with ExitCode, Output and Error.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [string[]]$ArgumentList = @(),

        [System.Collections.IDictionary]$Environment = [System.Environment]::GetEnvironmentVariables()
    )

    $check = @{ Name = $script:Name; ArgumentList = $ArgumentList; Environment = $Environment }
    return Invoke-PullRequestCheck @check -ScriptBlock {
        param($CheckArgument)
        $glob = @(Get-FrameworkFirstCodeGlob -Root $CheckArgument.Root)
        $range = Resolve-PullRequestCheckRange -CheckArgument $CheckArgument
        $diff = Invoke-PullRequestCheckGit -Root $CheckArgument.Root -ArgumentList @('diff', '--name-status', '-M', '-z', "$($range.Base)...$($range.Head)")
        $file = @(Select-FrameworkFirstCodeFile -Paths @(Get-FrameworkFirstChangedPath -Output $diff) -Globs $glob)
        Find-FrameworkFirstProblem -File $file -Body $CheckArgument.Body
    }
}

Export-ModuleMember -Function Find-FrameworkFirstLine, Get-FrameworkFirstChangedPath, Select-FrameworkFirstCodeFile,
Get-FrameworkFirstCodeGlob, Find-FrameworkFirstProblem, Invoke-FrameworkFirstCheck
