#Requires -Version 7.6

<#
.SYNOPSIS
Checks that a commit can be released, writes the notes of the release and returns what the release publishes.
.DESCRIPTION
The version comes from Directory.Build.props, the notes from CHANGELOG.md and the earlier versions from the tags of the clone, which therefore has to hold all of them.
It refuses another ref than main or a release/<name> branch, a version that is not SemVer, a version whose tag is on another commit or whose release is published, a changelog without a dated section for the version, and entries under Unreleased.
The tag of the version may stand on the released commit while the release is not published, so a failed run can be repeated.
A prerelease gets only its own image tag.
Every other version also gets X.Y when no higher patch of its minor has a tag, and X and latest when no higher version has a tag.
.PARAMETER Ref
The full name of the ref that is released, such as refs/heads/main.
.PARAMETER Commit
The full SHA of the commit that is released.
.PARAMETER PublishedTag
The tags that have a published release.
.PARAMETER NotesPath
The file that the notes of the release are written to.
.PARAMETER Root
The folder of the repository.
.EXAMPLE
pwsh scripts/New-ReleasePlan.ps1 -Ref refs/heads/main -Commit (git rev-parse HEAD) -NotesPath release-notes.md
.OUTPUTS
System.Management.Automation.PSCustomObject with Version, Prerelease, Latest and ImageTags, the tags of the images without the suffix of a variant.
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory)]
    [string]$Ref,

    [Parameter(Mandatory)]
    [string]$Commit,

    [AllowEmptyCollection()]
    [string[]]$PublishedTag = @(),

    [Parameter(Mandatory)]
    [string]$NotesPath,

    [string]$Root = (Split-Path -Parent $PSScriptRoot)
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# A failed git call ends the script
$PSNativeCommandUseErrorActionPreference = $true

function Get-ChangelogSection
{
    <#
    .SYNOPSIS
    The first section whose heading fits the pattern, with its heading, up to the next heading of the same level. Nothing without such a section.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Heading
    )

    $section = [System.Collections.Generic.List[string]]::new()
    foreach ($line in $Lines)
    {
        if ($section.Count -gt 0)
        {
            if ($line -cmatch '^## ')
            {
                break
            }
            $section.Add($line)
        }
        elseif ($line -cmatch $Heading)
        {
            $section.Add($line)
        }
    }

    return [string[]]$section
}

if ($Ref -cnotmatch '^refs/heads/(main|release/[^/]+)\z')
{
    throw "A release starts from main or from a release/<version> branch, not from $Ref."
}

$props = [xml](Get-Content -LiteralPath (Join-Path $Root 'Directory.Build.props') -Raw)
$versions = @($props.SelectNodes('/Project/PropertyGroup/Version'))
if ($versions.Count -ne 1)
{
    throw "Directory.Build.props needs exactly one <Version>, and it has $($versions.Count)."
}
$version = $versions[0].InnerText

$number = '(?:0|[1-9][0-9]*)'
$identifier = "(?:$number|[0-9]*[A-Za-z-][0-9A-Za-z-]*)"
if ($version -cnotmatch "^(?<major>$number)\.(?<minor>$number)\.$number(?<pre>-$identifier(?:\.$identifier)*)?\z")
{
    throw "The version '$version' is not SemVer, such as 1.2.3 or 1.2.3-rc.1."
}
$major = $Matches['major']
$minor = $Matches['minor']
$prerelease = $Matches.ContainsKey('pre')

if ((git -C $Root rev-parse --is-shallow-repository) -cne 'false')
{
    throw "The folder $Root is not a clone with its whole history, so the tags of the earlier versions can be missing."
}
$tags = @(git -C $Root tag --list)

$tag = "v$version"
if ($tag -cin $tags)
{
    $tagged = git -C $Root rev-parse "refs/tags/$tag^{commit}"
    if ($tagged -cne $Commit)
    {
        throw "The tag $tag is already on commit $tagged. Raise <Version> in Directory.Build.props."
    }
    if ($tag -cin $PublishedTag)
    {
        throw "The release $tag is already published. Raise <Version> in Directory.Build.props."
    }
}

$changelog = @(Get-Content -LiteralPath (Join-Path $Root 'CHANGELOG.md'))
$unreleased = @(Get-ChangelogSection -Lines $changelog -Heading '^## Unreleased\s*\z')
if (@($unreleased | Select-Object -Skip 1 | Where-Object { $_.Trim() }).Count -gt 0)
{
    throw "CHANGELOG.md still has entries under '## Unreleased'. Move them under '## $version - <YYYY-MM-DD>'."
}
$heading = "^## $([regex]::Escape($version)) - [0-9]{4}-[0-9]{2}-[0-9]{2}\s*\z"
$section = @(Get-ChangelogSection -Lines $changelog -Heading $heading)
if ($section.Count -eq 0)
{
    throw "CHANGELOG.md has no heading '## $version - <YYYY-MM-DD>'."
}
# A sub-heading alone says nothing about the release
if (@($section | Select-Object -Skip 1 | Where-Object { $_ -cnotmatch '^\s*(#.*)?\z' }).Count -eq 0)
{
    throw "The section of $version in CHANGELOG.md is empty."
}

$imageTags = [System.Collections.Generic.List[string]]::new()
$imageTags.Add($version)
$latest = $false
if (-not $prerelease)
{
    $current = [version]$version
    # Only the tags of stable versions count, and [version] compares 2.10.0 and 2.9.1 as numbers
    $higher = @(
        foreach ($name in $tags)
        {
            if ($name -cmatch "^v(?<stable>$number\.$number\.$number)\z" -and [version]$Matches['stable'] -gt $current)
            {
                [version]$Matches['stable']
            }
        })
    if (@($higher | Where-Object { $_.Major -eq $current.Major -and $_.Minor -eq $current.Minor }).Count -eq 0)
    {
        $imageTags.Add("$major.$minor")
    }
    $latest = $higher.Count -eq 0
    if ($latest)
    {
        $imageTags.Add($major)
        $imageTags.Add('latest')
    }
}

Set-Content -LiteralPath $NotesPath -Value (($section -join "`n").TrimEnd())

return [pscustomobject]@{
    Version    = $version
    Prerelease = $prerelease
    Latest     = $latest
    ImageTags  = [string[]]$imageTags
}
