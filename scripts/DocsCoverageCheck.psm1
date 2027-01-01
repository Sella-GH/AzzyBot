# The documentation coverage check: a pull request that changes what a document covers reviews that document, and a changed document gets a new review date.
# scripts/Test-DocumentationCoverage.ps1 is the command line, and docs/000-handbook/030-documentation.md owns the rule.
#
# A line of the pull request text outside fenced code and HTML comments waives findings, in any letter case:
#   Documentation: none needed - <reason>    every finding
#   Documentation: not reviewed - <reason>   the findings about the review date of a changed document
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFiles.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFrontMatterParser.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckMarkdown.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')
Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')
Import-Module (Join-Path $PSScriptRoot 'PullRequestCheck.psm1')

$script:Name = 'documentation-coverage-check'
# An en dash or an em dash counts as the separator too, because an editor or a bot may write one
$script:Waiver = [regex]::new('^\s*(?:[-*+]\s+)?documentation\s*:\s*(none needed|not reviewed)\s*[\u2013\u2014:-](.*)\z', 'IgnoreCase, CultureInvariant')
# A uses: line pinned to a full commit, with an optional comment that names the tag
$script:PinLine = [regex]::new('^(\s*(?:-\s+)?uses:\s*[^@\s]+@)[0-9a-f]{40}(?:\s+#\s*\S+)?\s*\z', 'CultureInvariant')
$script:Shown = 5

function Get-DocumentationCoverageWaiver
{
    <#
    .SYNOPSIS
    What the pull request text waives, from the lines that give a real reason.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with All, which waives every finding, and Review, which waives the findings about the review date.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Body
    )

    $all = $false
    $review = $false
    foreach ($line in Get-MarkdownProseLine -Text $Body -CutComment)
    {
        $match = $script:Waiver.Match($line.Text)
        if (-not $match.Success)
        {
            continue
        }
        if (-not (Test-PullRequestCheckText -Text $match.Groups[2].Value))
        {
            continue
        }
        $review = $true
        if ($match.Groups[1].Value.ToLowerInvariant() -ceq 'none needed')
        {
            $all = $true
        }
    }

    return [pscustomobject]@{ All = $all; Review = $review }
}

function Test-DocumentationCoverageToday
{
    <#
    .SYNOPSIS
    Whether a review date is today, which is the UTC date of the instant or the date that a clock ahead of UTC already shows.
    .DESCRIPTION
    The check can run in UTC while the date is the local one of the author, and a clock is at most 14 hours ahead.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Date,

        [Parameter(Mandatory)]
        [System.DateTimeOffset]$Now
    )

    $first = $Now.UtcDateTime.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    $last = $Now.UtcDateTime.AddHours(14).ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)

    return $Date -ceq $first -or $Date -ceq $last
}

function Test-DocumentationCoveragePinOnly
{
    <#
    .SYNOPSIS
    Whether every changed line of a diff without context only moves a pinned action to another commit.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Diff
    )

    $removed = [System.Collections.Generic.List[string]]::new()
    $added = [System.Collections.Generic.List[string]]::new()
    $inHunk = $false
    foreach ($line in $Diff -split "`r?`n")
    {
        if ($line -cmatch '^@@')
        {
            $inHunk = $true
            continue
        }
        if (-not $inHunk -or $line -ceq '' -or ($line[0] -cne '-' -and $line[0] -cne '+'))
        {
            continue
        }
        $pin = $script:PinLine.Match($line.Substring(1))
        if (-not $pin.Success)
        {
            return $false
        }
        if ($line[0] -ceq '-')
        {
            $removed.Add($pin.Groups[1].Value)
        }
        else
        {
            $added.Add($pin.Groups[1].Value)
        }
    }

    return $added.Count -gt 0 -and ($added -join "`n") -ceq ($removed -join "`n")
}

function Get-DocumentationCoverageChange
{
    <#
    .SYNOPSIS
    The changed paths of the pull request.
    .DESCRIPTION
    Without a head the working tree counts: staged, unstaged and untracked files.
    A rename or a copy counts with both paths, and a file that only moves action pins is no trigger.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with All, every changed path, Trigger, those that count for a covering document, and Renamed, the old path of each new one.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Base,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$Head
    )

    $range = if ($Head) { "$Base...$Head" } else { $Base }
    $status = Invoke-PullRequestCheckGit -Root $Root -ArgumentList @('diff', '--name-status', '-M', '-z', $range, '--')
    $all = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    $pins = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $renamed = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($entry in ConvertFrom-PullRequestCheckNameStatus -Output $status)
    {
        foreach ($path in $entry.Path)
        {
            $null = $all.Add($path)
        }
        if ($entry.Status -ceq 'R')
        {
            $renamed[$entry.Path[1]] = $entry.Path[0]
        }
        if ($entry.Status -ceq 'M')
        {
            $diff = Invoke-PullRequestCheckGit -Root $Root -ArgumentList @(
                'diff', '-U0', '--no-color', '--no-ext-diff', $range, '--', ":(literal)$($entry.Path[0])")
            if (Test-DocumentationCoveragePinOnly -Diff $diff)
            {
                $null = $pins.Add($entry.Path[0])
            }
        }
    }
    if (-not $Head)
    {
        foreach ($path in (Invoke-PullRequestCheckGit -Root $Root -ArgumentList @(
                    'ls-files', '--others', '--exclude-standard', '-z')).Split([char]0))
        {
            if ($path -ne '')
            {
                $null = $all.Add($path)
            }
        }
    }

    return [pscustomobject]@{
        All = [string[]]@($all)
        Trigger = [string[]]@($all | Where-Object { -not $pins.Contains($_) })
        Renamed = $renamed
    }
}

function Get-DocumentationCoverageValue
{
    <#
    .SYNOPSIS
    The text of a front matter value of a text, or $null when it has none.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [string]$Key
    )

    $frontMatter = Get-DocsCheckFrontMatter -Document $Document
    if ($null -eq $frontMatter -or -not $frontMatter.Entries.Contains($Key) -or $frontMatter.Entries[$Key].IsList)
    {
        return $null
    }

    return $frontMatter.Entries[$Key].Value
}

function Get-DocumentationCoverageFinding
{
    <#
    .SYNOPSIS
    The findings of the documents under docs/ and the further folders of documentation.folders for a pull request.
    .DESCRIPTION
    CheckArgument is what Read-PullRequestCheckArgument returns, and Now the instant that decides which date is today.
    A document whose covers globs match a changed file, and that is not changed itself, needs a review.
    A changed document that is no index and no record needs a new last_reviewed, also when it was renamed, and a rename alone changes no document.
    A document reviewed today passes both.
    With a head the documents of the head count, also when the working tree holds others.
    Place names the text that can waive a finding.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Where and Message.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$CheckArgument,

        [System.DateTimeOffset]$Now = [System.TimeProvider]::System.GetUtcNow(),

        [ValidateSet('pull request', 'commit message')]
        [string]$Place = 'pull request'
    )

    $root = $CheckArgument.Root
    $range = Resolve-PullRequestCheckRange -CheckArgument $CheckArgument
    $mergeBase = (Invoke-PullRequestCheckGit -Root $root -ArgumentList @('merge-base', $range.Base, $range.Head)).Trim()
    # The working tree is compared with the merge base too, so that what the base gained since does not count
    $from = if ($CheckArgument.Head) { $range.Base } else { $mergeBase }
    $change = Get-DocumentationCoverageChange -Root $root -Base $from -Head $CheckArgument.Head
    $changed = [System.Collections.Generic.HashSet[string]]::new([string[]]$change.All, [System.StringComparer]::Ordinal)
    $waived = Get-DocumentationCoverageWaiver -Body $CheckArgument.Body
    $configuration = (Get-CheckConfiguration -Root $root).Documentation
    $folders = [string[]]@(@('docs') + $configuration.Folders)
    # A workflow checks out the merge of the pull request with its base, whose documents can hold a date or a name that only the base gained
    $merged = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    if ($CheckArgument.Head)
    {
        $status = Invoke-PullRequestCheckGit -Root $root -ArgumentList (
            @('diff', '--name-status', '-M', '-z', $CheckArgument.Head, '--') + $folders)
        foreach ($entry in ConvertFrom-PullRequestCheckNameStatus -Output $status)
        {
            $merged[$entry.Path[-1]] = $entry.Path[0]
        }
        foreach ($untracked in (Invoke-PullRequestCheckGit -Root $root -ArgumentList (
                    @('ls-files', '--others', '--exclude-standard', '-z', '--') + $folders)).Split([char]0))
        {
            $merged[$untracked] = $untracked
        }
    }

    foreach ($path in Get-DocsCheckDocumentFile -Root $root -Exclude $configuration.Exclude)
    {
        if ((Get-DocsCheckDocumentFolder -Path $path -Folders $configuration.Folders) -ceq '' -or
            -not [System.IO.File]::Exists([System.IO.Path]::Combine($root, $path)))
        {
            continue
        }
        $file = Read-DocsCheckFile -Root $root -RelativePath $path
        if ($merged.ContainsKey($path))
        {
            $path = $merged[$path]
            $committed = Invoke-Git -Path $root -ArgumentList @(
                'show', "$($CheckArgument.Head):$path") -OnFailure Result
            if ($committed.ExitCode -ne 0)
            {
                continue
            }
            $file.Text = $committed.Output
        }
        $doc = ConvertTo-DocsCheckDocument -Path $path -Text $file.Text -ByteCount $file.ByteCount
        $frontMatter = Get-DocsCheckFrontMatter -Document $doc
        if ($null -eq $frontMatter)
        {
            continue
        }
        $reviewed = Get-DocumentationCoverageValue -Document $doc -Key 'last_reviewed'
        $today = Test-DocumentationCoverageToday -Date "$reviewed" -Now $Now

        # A document that was only renamed did not change
        $same = -not $changed.Contains($path)
        if (-not $same)
        {
            $oldPath = if ($change.Renamed.ContainsKey($path)) { $change.Renamed[$path] } else { $path }
            $old = Invoke-Git -Path $root -ArgumentList @('show', "${mergeBase}:$oldPath") -OnFailure Result
            $same = $old.ExitCode -eq 0 -and $old.Output.ReplaceLineEndings() -ceq $file.Text.ReplaceLineEndings()
        }

        if ($same)
        {
            $covers = $frontMatter.Entries['covers']
            # A comma at the end of the list leaves an empty item
            $globs = [string[]]@(if ($null -ne $covers -and $covers.IsList) { $covers.Items | Where-Object { $_ } })
            if ($waived.All -or $today -or $globs.Count -eq 0)
            {
                continue
            }
            $matcher = [regex[]]@(New-PathGlobMatcher -Globs $globs -DotSegment)
            $hits = @($change.Trigger | Where-Object { Test-PathGlob -Matcher $matcher -Path $_ })
            if ($hits.Count -gt 0)
            {
                $shown = @($hits | Select-Object -First $script:Shown) -join ', '
                if ($hits.Count -gt $script:Shown)
                {
                    $shown = "$shown and $($hits.Count - $script:Shown) more"
                }
                [pscustomobject]@{ Where = $path; Message = "covered files changed ($shown). Review this document and update last_reviewed, or write `"Documentation: none needed - <reason>`" in the $Place" }
            }
            continue
        }

        $type = Get-DocumentationCoverageValue -Document $doc -Key 'type'
        if ($waived.Review -or $today -or $null -eq $reviewed -or $type -cin 'index', 'history' -or $old.ExitCode -ne 0)
        {
            continue
        }
        $oldDocument = ConvertTo-DocsCheckDocument -Path $path -Text $old.Output
        $before = Get-DocumentationCoverageValue -Document $oldDocument -Key 'last_reviewed'
        if ($before -ceq $reviewed)
        {
            [pscustomobject]@{ Where = $path; Message = "the document changed but last_reviewed is still $reviewed. Update it after checking the document against the code, or write `"Documentation: not reviewed - <reason>`" in the $Place" }
        }
    }
}

function Invoke-DocumentationCoverageCheck
{
    <#
    .SYNOPSIS
    Runs the check for the arguments of the command line and returns the result of Invoke-PullRequestCheck.
    .DESCRIPTION
    --pending, for a run before the pull request has a text, prints the findings and ends with exit code 0 unless the check itself failed.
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

    $rest = [string[]]@($ArgumentList | Where-Object { $_ -cne '--pending' })
    $result = Invoke-PullRequestCheck -Name $script:Name -ArgumentList $rest -Environment $Environment -ScriptBlock {
        param($checkArgument)
        Get-DocumentationCoverageFinding -CheckArgument $checkArgument
    }
    if ($rest.Count -lt $ArgumentList.Count -and $result.ExitCode -eq 1)
    {
        $result.ExitCode = 0
    }

    return $result
}

Export-ModuleMember -Function Get-DocumentationCoverageWaiver, Test-DocumentationCoverageToday,
Test-DocumentationCoveragePinOnly, Get-DocumentationCoverageChange, Get-DocumentationCoverageFinding,
Invoke-DocumentationCoverageCheck
