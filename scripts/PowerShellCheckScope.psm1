# Which files a run of scripts/Test-PowerShell.ps1 analyses: those that differ from the base, or every one.
# docs/500-operations/020-powershell-check.md#which-files-are-analysed describes the choice.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitBase.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTestGraph.psm1')
Import-Module (Join-Path $PSScriptRoot 'PinnedModule.psm1')

# The files that judge the others, by their paths inside the repository that holds the check
$script:CheckPath = 'scripts/Test-PowerShell.ps1'
$script:SettingsPath = 'PSScriptAnalyzerSettings.psd1'
$script:PinPath = 'scripts/tool-pins.json'

# What differs from the merge base of HEAD with the base in the working tree, or why that cannot be told
function Get-BranchChange
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [string]$Base = ''
    )

    $change = [pscustomobject]@{
        Base = $Base
        Commit = ''
        Changed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        Problem = ''
    }
    if (-not $Base)
    {
        $default = Resolve-GitBase -Path $Root -Base 'main'
        $change.Base = $default.Ref
        if (-not $default.Found)
        {
            $change.Problem = "$($change.Base) was not found"
            return $change
        }
    }

    $mergeBase = Invoke-Git -Path $Root -ArgumentList @('merge-base', $change.Base, 'HEAD') -OnFailure Result
    if ($mergeBase.ExitCode -ne 0)
    {
        $change.Problem = "git found no merge base of $($change.Base) and HEAD"
        return $change
    }
    $change.Commit = $mergeBase.Output.Trim()

    # Without renames a renamed file is a deleted and a new one, so both names count
    $differing = Invoke-Git -Path $Root -ArgumentList @(
        'diff', '--name-only', '--no-renames', '--relative', '-z', $change.Commit, '--') -OnFailure Result
    $untracked = Invoke-Git -Path $Root -ArgumentList @(
        'ls-files', '-z', '--others', '--exclude-standard') -OnFailure Result
    if ($differing.ExitCode -ne 0 -or $untracked.ExitCode -ne 0)
    {
        $change.Problem = "git could not list what differs from $($change.Base)"
        return $change
    }
    $names = ($differing.Output + $untracked.Output).Split([char]0, [System.StringSplitOptions]::RemoveEmptyEntries)
    $change.Changed.UnionWith([string[]]$names)
    # On the base branch itself nothing says which files the caller means
    if ($change.Changed.Count -eq 0)
    {
        $change.Problem = "nothing differs from $($change.Base)"
    }

    return $change
}

# Why a change also changes the judgement of the files that it leaves alone, or an empty text
function Find-JudgeChange
{
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        # What Get-BranchChange returns
        [Parameter(Mandatory)]
        [pscustomobject]$Change
    )

    if ($Change.Changed.Contains($script:SettingsPath))
    {
        return "$script:SettingsPath differs from $($Change.Base)"
    }
    # The file pins other tools too
    if ($Change.Changed.Contains($script:PinPath))
    {
        $before = Invoke-Git -Path $Root -ArgumentList @(
            'show', "$($Change.Commit):./$script:PinPath") -OnFailure Result
        # The properties of an object take a name in any capital letters, as the pins do
        $pin = if ($before.ExitCode -eq 0) { ($before.Output | ConvertFrom-Json).PSObject.Properties['PSScriptAnalyzer'] }
        if (($pin)?.Value.version -cne (Get-PinnedModuleVersion -Name PSScriptAnalyzer))
        {
            return "the pin of PSScriptAnalyzer differs from $($Change.Base)"
        }
    }

    $scripts = @($Change.Changed | Where-Object { $_ -cmatch '^scripts/.+\.ps[md]?1\z' } |
            Sort-Object -Culture 'en-US' -CaseSensitive)
    if ($scripts.Count -eq 0)
    {
        return ''
    }
    # The graph knows what the check loads, itself or through other modules, and also what names a file that is gone
    $graph = Get-LocalCheckScriptGraph -Root $Root
    if (-not $graph.Valid)
    {
        return 'a script does not parse or git could not list the scripts, so what the check loads is unknown'
    }
    foreach ($path in $scripts)
    {
        if ((Get-LocalCheckDependent -Graph $graph -Changed @($path)) -ccontains $script:CheckPath)
        {
            return "$path differs from $($Change.Base)"
        }
    }

    return ''
}

function Get-PowerShellCheckScope
{
    <#
    .SYNOPSIS
    The files that a run of the PowerShell check analyses, and the line that says which.
    .DESCRIPTION
    Those are the files that differ, in the working tree, from the merge base of HEAD with the base, staged or not, and the untracked ones that are not ignored.
    Without Base the base is origin/main, or the local main in a repository without a remote.
    Every file is analysed when that cannot be told, when nothing differs, or when what judges the files differs.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with File, the paths to analyse, and Summary, the line that says which.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        # Every PowerShell file of the repository, as git lists it
        [Parameter(Mandatory)]
        [string[]]$File,

        [string]$Base = '',

        [switch]$All
    )

    if ($All)
    {
        $reason = '-All is given'
    }
    # The rules are those beside this module, and only their own repository shows whether they changed
    elseif ([System.IO.Path]::GetRelativePath($Root, $PSScriptRoot) -cne 'scripts')
    {
        $reason = '-Path names a repository that does not hold this check'
    }
    else
    {
        $change = Get-BranchChange -Root $Root -Base $Base
        $reason = if ($change.Problem) { $change.Problem } else { Find-JudgeChange -Root $Root -Change $change }
    }

    if ($reason)
    {
        return [pscustomobject]@{ File = $File; Summary = "Every file is analysed, because $reason." }
    }

    return [pscustomobject]@{ File = @($File | Where-Object { $change.Changed.Contains($_) }); Summary = "Only the files that differ from $($change.Base) are analysed." }
}

Export-ModuleMember -Function Get-PowerShellCheckScope
