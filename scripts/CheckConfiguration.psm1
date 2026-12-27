# The configuration of the checks in one repository: scripts/checks.json, which belongs to the project, with the defaults of the keys that it leaves out.
# docs/500-operations/010-text-checks.md#the-configuration describes every key.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:ConfigurationPath = 'scripts/checks.json'
$script:Keys = @{
    documentation = @('exclude', 'unnumbered', 'folders', 'neighbours', 'commit')
    conventions = @('rules', 'exempt', 'diagnostics', 'names')
    frameworkFirst = @('code')
    pullRequest = @('exempt')
    spelling = @('exclude', 'allow')
    shell = @('exclude')
    workflowPins = @('advisories')
}
$script:PullRequestChecks = @('attribution-check', 'documentation-coverage-check', 'framework-first-check', 'title-length-check')

function Stop-CheckConfiguration
{
    <#
    .SYNOPSIS
    Throws the error of a configuration that cannot be used.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Message,

        [AllowNull()]
        [System.Exception]$InnerException = $null
    )

    throw [System.IO.InvalidDataException]::new("$script:ConfigurationPath $Message", $InnerException)
}

function Get-CheckConfigurationList
{
    <#
    .SYNOPSIS
    The list of non-empty strings under a key of a section, or the default when the section or the key is missing.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Section,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$Key,

        [AllowEmptyCollection()]
        [string[]]$Default = @()
    )

    if (-not $Section.Contains($Key))
    {
        return $Default
    }

    $value = $Section[$Key]
    if ($value -isnot [System.Collections.IList] -or
        @($value | Where-Object { $_ -isnot [string] -or $_ -eq '' }).Count -gt 0)
    {
        Stop-CheckConfiguration -Message "needs a list of non-empty strings in $Name.$Key."
    }

    return [string[]]@($value)
}

function Get-CheckConfigurationMap
{
    <#
    .SYNOPSIS
    The object from a name to its list under a key of a section, as an ordinal dictionary, which is empty when the key is missing.
    #>
    [OutputType([System.Collections.Generic.Dictionary[string, string[]]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Section,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $map = [System.Collections.Generic.Dictionary[string, string[]]]::new([System.StringComparer]::Ordinal)
    $key = $Name.Split('.')[-1]
    if ($Section.Contains($key))
    {
        $entries = $Section[$key]
        if ($entries -isnot [System.Collections.IDictionary])
        {
            Stop-CheckConfiguration -Message "needs an object from a name to its list in $Name."
        }
        foreach ($entry in @($entries.Keys | Where-Object { $_ -cnotmatch '^\$' }))
        {
            $map[$entry] = [string[]]@(Get-CheckConfigurationList -Section $entries -Name $Name -Key $entry)
        }
    }

    return $map
}

function Get-CheckConfigurationAllowance
{
    <#
    .SYNOPSIS
    The entries of spelling.allow, each with Path, its globs, Words and Reason, all of which it needs.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Section
    )

    if (-not $Section.Contains('allow'))
    {
        return
    }

    $entries = $Section['allow']
    if ($entries -isnot [System.Collections.IList] -or
        @($entries | Where-Object { $_ -isnot [System.Collections.IDictionary] }).Count -gt 0)
    {
        Stop-CheckConfiguration -Message 'needs a list of objects in spelling.allow.'
    }
    foreach ($entry in $entries)
    {
        foreach ($key in $entry.Keys)
        {
            if (@('path', 'words', 'reason') -cnotcontains $key -and $key -cnotmatch '^\$')
            {
                Stop-CheckConfiguration -Message "has the unknown key spelling.allow.$key. The keys are path, words, reason."
            }
        }
        $reason = if ($entry.Contains('reason')) { $entry['reason'] } else { $null }
        if ($reason -isnot [string] -or [string]::IsNullOrWhiteSpace($reason))
        {
            Stop-CheckConfiguration -Message 'needs a reason, a text, in every entry of spelling.allow.'
        }
        $path = [string[]]@(Get-CheckConfigurationList -Section $entry -Name 'spelling.allow' -Key 'path')
        $words = [string[]]@(Get-CheckConfigurationList -Section $entry -Name 'spelling.allow' -Key 'words')
        if ($path.Count -eq 0 -or $words.Count -eq 0)
        {
            Stop-CheckConfiguration -Message 'needs a list in path and in words of every entry of spelling.allow.'
        }

        [pscustomobject]@{ Path = $path; Words = $words; Reason = $reason }
    }
}

function Get-CheckConfigurationAdvisory
{
    <#
    .SYNOPSIS
    The entries of workflowPins.advisories, each with Address, Reason and Date, all of which it needs.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Section
    )

    if (-not $Section.Contains('advisories'))
    {
        return
    }

    $entries = $Section['advisories']
    if ($entries -isnot [System.Collections.IList] -or
        @($entries | Where-Object { $_ -isnot [System.Collections.IDictionary] }).Count -gt 0)
    {
        Stop-CheckConfiguration -Message 'needs a list of objects in workflowPins.advisories.'
    }
    $form = @{
        address = '^https://github\.com/advisories/GHSA(?:-[0-9a-z]{4}){3}\z'
        reason = '\S'
        date = '^[0-9]{4}-[0-9]{2}-[0-9]{2}\z'
    }
    foreach ($entry in $entries)
    {
        $unknown = @($entry.Keys | Where-Object { -not $form.ContainsKey($_) -and $_ -cnotmatch '^\$' })
        if ($unknown.Count -gt 0)
        {
            Stop-CheckConfiguration -Message (
                "has the unknown key workflowPins.advisories.$($unknown[0]). The keys are address, date, reason.")
        }
        foreach ($key in $form.Keys)
        {
            if ($entry[$key] -isnot [string] -or $entry[$key] -cnotmatch $form[$key])
            {
                Stop-CheckConfiguration -Message (
                    'needs address (https://github.com/advisories/GHSA-...), reason and date (2026-12-25), ' +
                    'each as a text, in every entry of workflowPins.advisories.')
            }
        }

        [pscustomobject]@{ Address = $entry['address']; Reason = $entry['reason']; Date = $entry['date'] }
    }
}

function Get-CheckConfigurationFolder
{
    <#
    .SYNOPSIS
    The folders of documentation.folders, each as a path below the root with forward slashes, which is neither docs nor inside it and holds no wildcard.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Section
    )

    $folders = [string[]]@(Get-CheckConfigurationList -Section $Section -Name 'documentation' -Key 'folders')
    foreach ($folder in $folders)
    {
        if ($folder -cnotmatch '^(?!docs(?:/|\z))(?:(?!\.{1,2}(?:/|\z))[^/\\:*?\[\]]+(?:/(?!\z)|\z))+\z')
        {
            Stop-CheckConfiguration -Message (
                "names $folder in documentation.folders. A folder is a path below the root such as server/guides, " +
                'without a wildcard and without a slash at its end, and docs is always one.')
        }
    }

    return $folders
}

function Get-CheckConfigurationNeighbour
{
    <#
    .SYNOPSIS
    The repositories of documentation.neighbours, each as owner/name, and each name once, because the folder beside this repository has only the name.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Section
    )

    $neighbours = [string[]]@(Get-CheckConfigurationList -Section $Section -Name 'documentation' -Key 'neighbours')
    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($neighbour in $neighbours)
    {
        if ($neighbour -cnotmatch '^[A-Za-z0-9-]+/(?!\.{1,2}\z)[A-Za-z0-9._-]+\z')
        {
            Stop-CheckConfiguration -Message "names $neighbour in documentation.neighbours. A neighbour is a repository as owner/name."
        }
        if (-not $names.Add($neighbour.Split('/')[1]))
        {
            Stop-CheckConfiguration -Message "names two repositories $($neighbour.Split('/')[1]) in documentation.neighbours."
        }
    }

    return $neighbours
}

function Get-CheckConfiguration
{
    <#
    .SYNOPSIS
    The configuration of the checks for a repository, with the default of every key that scripts/checks.json leaves out, or of all of them without the file.
    .DESCRIPTION
    pullRequest.exempt takes only a login that ends in [bot], because GitHub gives no person such a name.
    A key that starts with $ is a comment, and any other unknown key and a value of the wrong kind throw an InvalidDataException.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Documentation, Conventions, FrameworkFirst, PullRequest, Spelling, Shell and WorkflowPins.
    Documentation has Exclude, the globs of the documents that the documentation check skips, Unnumbered, the globs of the documents that need no number, Folders, the folders of documents beside docs/, Neighbours, the repositories beside this one as owner/name, and Commit, whether a commit has to hold the documents that cover its files.
    Conventions has Rules, the optional rules that are switched on, Exempt, an ordinal dictionary from a rule or * to its globs, and Diagnostics, the globs of the analyser sources.
    FrameworkFirst has Code, the globs of the paths that count as code.
    PullRequest has Exempt, an ordinal dictionary from a check of the pull request text or * to the logins of the bots that it skips.
    Spelling has Exclude, the globs of the files that the spelling check skips, and Allow, the words that stay in the files of some globs.
    Shell has Exclude, the globs of the files that another tool writes, which the check of the shell scripts skips.
    WorkflowPins has Advisories, the advisories that the project accepts for a pinned action.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $data = [ordered]@{}
    $folder = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Root)
    $file = Join-Path $folder $script:ConfigurationPath
    if (Test-Path -LiteralPath $file -PathType Leaf)
    {
        try
        {
            $data = [System.IO.File]::ReadAllText($file) | ConvertFrom-Json -AsHashtable -NoEnumerate
        }
        catch [System.ArgumentException]
        {
            Stop-CheckConfiguration -Message "is not valid JSON: $($_.Exception.Message)" -InnerException $_.Exception
        }
        if ($data -isnot [System.Collections.IDictionary])
        {
            Stop-CheckConfiguration -Message 'must hold a JSON object.'
        }
    }

    $sections = @{}
    foreach ($name in $script:Keys.Keys)
    {
        $sections[$name] = if ($data.Contains($name)) { $data[$name] } else { @{} }
        if ($sections[$name] -isnot [System.Collections.IDictionary])
        {
            Stop-CheckConfiguration -Message "needs an object in $name."
        }
        foreach ($key in $sections[$name].Keys)
        {
            if ($script:Keys[$name] -cnotcontains $key -and $key -cnotmatch '^\$')
            {
                Stop-CheckConfiguration -Message "has the unknown key $name.$key. The keys are $($script:Keys[$name] -join ', ')."
            }
        }
    }
    foreach ($name in $data.Keys)
    {
        if ($script:Keys.Keys -cnotcontains $name -and $name -cnotmatch '^\$')
        {
            Stop-CheckConfiguration -Message "has the unknown key $name. The keys are $(@($script:Keys.Keys | Sort-Object) -join ', ')."
        }
    }

    $exempt = Get-CheckConfigurationMap -Section $sections.conventions -Name 'conventions.exempt'
    $bots = Get-CheckConfigurationMap -Section $sections.pullRequest -Name 'pullRequest.exempt'
    foreach ($check in $bots.Keys)
    {
        if ($check -cne '*' -and $script:PullRequestChecks -cnotcontains $check)
        {
            Stop-CheckConfiguration -Message "names the unknown check $check in pullRequest.exempt. The checks are $($script:PullRequestChecks -join ', ')."
        }
        $people = @($bots[$check] | Where-Object { $_ -notmatch '\[bot\]\z' })
        if ($people.Count -gt 0)
        {
            Stop-CheckConfiguration -Message "exempts $($people -join ', ') in pullRequest.exempt.$check, which is no login of a bot. Such a login ends in [bot]."
        }
    }

    $commit = $sections.documentation.Contains('commit') ? $sections.documentation['commit'] : $false
    if ($commit -isnot [bool])
    {
        Stop-CheckConfiguration -Message 'needs true or false in documentation.commit.'
    }

    $codeList = @{
        Section = $sections.frameworkFirst
        Name = 'frameworkFirst'
        Key = 'code'
        Default = @('src/**', 'tests/**', 'tools/**', 'samples/**', 'scripts/**', 'Directory.*.props', 'Directory.*.targets')
    }
    return [pscustomobject]@{
        Documentation = [pscustomobject]@{
            Exclude = [string[]]@(Get-CheckConfigurationList -Section $sections.documentation -Name 'documentation' -Key 'exclude')
            Unnumbered = [string[]]@(
                Get-CheckConfigurationList -Section $sections.documentation -Name 'documentation' -Key 'unnumbered')
            Folders = [string[]]@(Get-CheckConfigurationFolder -Section $sections.documentation)
            Neighbours = [string[]]@(Get-CheckConfigurationNeighbour -Section $sections.documentation)
            Commit = $commit
        }
        Conventions = [pscustomobject]@{
            Rules = [string[]]@(Get-CheckConfigurationList -Section $sections.conventions -Name 'conventions' -Key 'rules')
            Exempt = $exempt
            Diagnostics = [string[]]@(Get-CheckConfigurationList -Section $sections.conventions -Name 'conventions' -Key 'diagnostics')
            Names = [string[]]@(Get-CheckConfigurationList -Section $sections.conventions -Name 'conventions' -Key 'names')
        }
        FrameworkFirst = [pscustomobject]@{
            Code = [string[]]@(Get-CheckConfigurationList @codeList)
        }
        PullRequest = [pscustomobject]@{
            Exempt = $bots
        }
        Spelling = [pscustomobject]@{
            Exclude = [string[]]@(Get-CheckConfigurationList -Section $sections.spelling -Name 'spelling' -Key 'exclude')
            Allow = [pscustomobject[]]@(Get-CheckConfigurationAllowance -Section $sections.spelling)
        }
        Shell = [pscustomobject]@{
            Exclude = [string[]]@(Get-CheckConfigurationList -Section $sections.shell -Name 'shell' -Key 'exclude')
        }
        WorkflowPins = [pscustomobject]@{
            Advisories = [pscustomobject[]]@(Get-CheckConfigurationAdvisory -Section $sections.workflowPins)
        }
    }
}

Export-ModuleMember -Function Get-CheckConfiguration
