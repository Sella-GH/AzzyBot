# The check of a commit before it is made: no AI attribution in its message, and a document that covers a staged file is reviewed in the same commit or the message says why not.
# .githooks/commit-msg runs it through scripts/Test-CommitMessage.ps1, and docs/500-operations/050-hooks.md#the-commit-msg-hook describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'AttributionCheck.psm1')
Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCoverageCheck.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')

function Get-CommitMessageText
{
    <#
    .SYNOPSIS
    The message in the file that Git gives to the hook, without the part that Git removes: the comments and, with git commit --verbose, the diff.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $file = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $lines = foreach ($line in [System.IO.File]::ReadAllLines($file))
    {
        if ($line -cmatch '^\S+ -+ >8 -+\z')
        {
            break
        }
        if ($line -cnotmatch '^#')
        {
            $line
        }
    }

    return $lines -join "`n"
}

function New-StagedCommit
{
    <#
    .SYNOPSIS
    A commit of the index on top of HEAD that no branch holds, so that a check of a range of commits can read what is staged. Git removes it later.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'It adds an object that nothing refers to and changes no branch, index or file (2026-12-24).')]
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $tree = Invoke-Git -Path $Root -ArgumentList @('write-tree')

    return "$(Invoke-Git -Path $Root -ArgumentList @('commit-tree', "$tree", '-p', 'HEAD', '-m', 'staged'))"
}

function Get-CommitMessageProblem
{
    <#
    .SYNOPSIS
    One line for each finding of a commit that is about to be made, with the message in a file.
    .DESCRIPTION
    The documents are checked when documentation.commit is on in scripts/checks.json.
    MessageOnly leaves them out, for a merge, a cherry-pick and a revert, whose changes were checked before.
    The first commit of a repository has nothing to compare with.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$MessageFile,

        [switch]$MessageOnly,

        [System.DateTimeOffset]$Now = [System.TimeProvider]::System.GetUtcNow()
    )

    $Root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Root)
    $problems = [System.Collections.Generic.List[string]]::new()
    $message = Get-CommitMessageText -Path $MessageFile
    $commit = [pscustomobject]@{ Sha = 'message'; Author = ''; Committer = ''; Message = $message }
    foreach ($finding in Find-AttributionProblem -Commits @($commit))
    {
        $problems.Add("$($finding.Where): $($finding.Message)")
    }

    $head = Invoke-Git -Path $Root -ArgumentList @('rev-parse', '--verify', '--quiet', 'HEAD') -OnFailure Null
    if ($head -and -not $MessageOnly -and (Get-CheckConfiguration -Root $Root).Documentation.Commit)
    {
        $checkArgument = [pscustomobject]@{
            Root = $Root
            Base = "$head"
            Head = New-StagedCommit -Root $Root
            Body = $message
        }
        foreach ($finding in Get-DocumentationCoverageFinding -CheckArgument $checkArgument -Now $Now -Place 'commit message')
        {
            $problems.Add("$($finding.Where): $($finding.Message)")
        }
    }

    return $problems.ToArray()
}

Export-ModuleMember -Function Get-CommitMessageText, Get-CommitMessageProblem
