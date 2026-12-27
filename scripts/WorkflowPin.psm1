# The question to GitHub about the pinned actions: whether the version beside a commit is right, and whether an advisory names it.
# docs/500-operations/120-pins-of-the-actions.md describes the question and the exceptions.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GhCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitOrigin.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')

$script:PinFile = '(?:^|/)\.github/(?:workflows/[^/]+|actions/(?:.+/)?action)\.ya?ml\z'
$script:Pin = [regex]::new(
    '^(?<repository>[A-Za-z0-9._-]+/[A-Za-z0-9._-]+)(?:/[^@]*)?@(?<commit>[0-9a-f]{40})\z', 'CultureInvariant')
$script:Branch = [regex]::new('^(?<name>\S+) on [0-9]{4}-[0-9]{2}-[0-9]{2}\z', 'CultureInvariant')

function Get-WorkflowPin
{
    <#
    .SYNOPSIS
    The pinned actions and workflows of other repositories in the working copy, or in a commit.
    .DESCRIPTION
    It reads every folder .github, also one below another folder.
    A pin of the repository behind origin is left out, because its own history explains the commit.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Repository, Commit, Version, which is the comment behind the pin, and Place, as file:line.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [string]$Commit = ''
    )

    $own = Get-OriginRepository -Root $Root
    $listing = $Commit ?
    @('ls-tree', '-r', '--name-only', $Commit) :
    @('ls-files', '--cached', '--others', '--exclude-standard')
    foreach ($file in @(Invoke-Git -Path $Root -ArgumentList $listing -UnquotedPaths) -cmatch $script:PinFile)
    {
        $path = [System.IO.Path]::Combine($Root, $file)
        if (-not $Commit -and -not [System.IO.File]::Exists($path))
        {
            continue
        }
        $lines = $Commit ?
        @(Invoke-Git -Path $Root -ArgumentList @('show', "${Commit}:$file")) :
        [System.IO.File]::ReadAllLines($path)
        $document = Read-WorkflowDocument -Lines $lines -Path $file
        foreach ($entry in $document.Entry | Where-Object Key -CEQ 'uses')
        {
            $match = $script:Pin.Match($entry.Value)
            if (-not $match.Success -or $match.Groups['repository'].Value -eq $own)
            {
                continue
            }
            $comment = ''
            $null = $document.Comment.TryGetValue($entry.Index, [ref]$comment)
            [pscustomobject]@{
                Repository = $match.Groups['repository'].Value
                Commit = $match.Groups['commit'].Value
                Version = "$comment" -replace '\s*#\s*workflow-form:.*\z', ''
                Place = "${file}:$($entry.Index + 1)"
            }
        }
    }
}

function Select-ChangedWorkflowPin
{
    <#
    .SYNOPSIS
    The pins that a commit does not have with the same commit and version, wherever they stand.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as Get-WorkflowPin returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$WorkflowPin,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$KnownPin
    )

    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($old in $KnownPin)
    {
        $null = $names.Add("$($old.Repository)@$($old.Commit) $($old.Version)")
    }
    foreach ($new in $WorkflowPin)
    {
        if (-not $names.Contains("$($new.Repository)@$($new.Commit) $($new.Version)"))
        {
            $new
        }
    }
}

function Read-GitHubAnswer
{
    <#
    .SYNOPSIS
    What gh answers to a GET of the GitHub API, cut down by a query of jq, or nothing when GitHub does not know the address.
    .DESCRIPTION
    Every other failure throws, because a question without an answer is no good answer.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Address,

        [Parameter(Mandatory)]
        [string]$Query
    )

    if (-not (Find-Gh))
    {
        throw [System.InvalidOperationException]::new('gh is not installed, and only it can ask GitHub about the pins.')
    }
    $answer = Invoke-Gh -Path $Root -ArgumentList @('api', $Address, '--jq', $Query)
    if ($answer.ExitCode -eq 0)
    {
        return $answer.Output
    }
    # 422 stands for a tag or a commit that does not exist
    if ($answer.Error -cnotmatch '\(HTTP (?:404|422)\)')
    {
        throw [System.InvalidOperationException]::new(
            "gh got no answer for $Address. It needs the network and a login (gh auth login), or in a workflow the token of the run in GH_TOKEN: $($answer.Error)")
    }
}

function Get-PinVersionProblem
{
    <#
    .SYNOPSIS
    What is wrong with the version of a pin, or nothing.
    .DESCRIPTION
    A tag has to point to the commit.
    A branch stands only for an action without releases, has to be the default one and has to hold the commit.
    A commit that only a fork has fails both ways, although GitHub shows it under the name of the original.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject]$Pin
    )

    $source = "repos/$($Pin.Repository)"
    $branch = $script:Branch.Match($Pin.Version)
    if (-not $branch.Success)
    {
        # The full name, because a branch may have the same short one
        $commit = Read-GitHubAnswer -Root $Root -Address "$source/commits/refs/tags/$($Pin.Version)" -Query '.sha'
        if (-not $commit)
        {
            "$($Pin.Repository) has no tag $($Pin.Version). The comment names the tag, or <branch> on <date> for an action without releases"
        }
        elseif ($commit -cne $Pin.Commit)
        {
            "the tag $($Pin.Version) of $($Pin.Repository) is the commit $commit, and the pin is another one"
        }
        return
    }

    $name = $branch.Groups['name'].Value
    $default = Read-GitHubAnswer -Root $Root -Address $source -Query '.default_branch'
    if ($default -cne $name)
    {
        "$name is not the default branch of $($Pin.Repository)"
        return
    }
    if ((Read-GitHubAnswer -Root $Root -Address "$source/releases?per_page=1" -Query 'length') -cne '0')
    {
        "$($Pin.Repository) has releases. Pin one of them and name its tag"
        return
    }
    $status = Read-GitHubAnswer -Root $Root -Address "$source/compare/$name...$($Pin.Commit)" -Query '.status'
    if ($status -cnotin 'identical', 'behind')
    {
        "the commit $($Pin.Commit) is not on the branch $name of $($Pin.Repository)"
    }
}

function Get-PinAdvisory
{
    <#
    .SYNOPSIS
    The advisories that name the version of a pin, or for a branch every advisory of the action.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with address, severity and fixed, the versions that repair it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject]$Pin
    )

    $version = $script:Branch.IsMatch($Pin.Version) ? '' : "@$($Pin.Version -creplace '^v', '')"
    $question = @{
        Address = "advisories?ecosystem=actions&per_page=100&affects=$($Pin.Repository)$version"
        Query = '[.[] | {address: .html_url, severity, fixed: [.vulnerabilities[].first_patched_version | strings]}]'
    }
    $answer = Read-GitHubAnswer -Root $Root @question
    if ($answer)
    {
        return ConvertFrom-Json -InputObject $answer
    }
}

function Get-WorkflowPinProblem
{
    <#
    .SYNOPSIS
    One line for each place with a pin whose version is wrong or that an advisory names, as file:line: message.
    .DESCRIPTION
    Accepted holds the advisories that the project accepts, as Get-CheckConfiguration returns them.
    With Complete an exception that no pin needs is a problem too, so WorkflowPin has to hold every pin of the repository.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$WorkflowPin,

        [AllowEmptyCollection()]
        [pscustomobject[]]$Accepted = @(),

        [switch]$Complete
    )

    # An array has a method Address, which hides the property of its items
    $exceptions = @(foreach ($entry in $Accepted) { $entry.Address })
    $needed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($group in $WorkflowPin | Group-Object -Property Repository, Commit, Version)
    {
        $first = $group.Group[0]
        $problems = @(
            Get-PinVersionProblem -Root $Root -Pin $first
            foreach ($advisory in Get-PinAdvisory -Root $Root -Pin $first)
            {
                if ($advisory.address -in $exceptions)
                {
                    $null = $needed.Add($advisory.address)
                    continue
                }
                $fix = $advisory.fixed.Count -gt 0 ? "fixed in $($advisory.fixed -join ', ')" : 'without a fix'
                "$($first.Repository) $($first.Version) has the advisory $($advisory.address) ($($advisory.severity), $fix)"
            })
        foreach ($place in $group.Group.Place)
        {
            foreach ($problem in $problems)
            {
                "${place}: $problem"
            }
        }
    }
    if ($Complete)
    {
        foreach ($address in $exceptions | Where-Object { -not $needed.Contains($_) })
        {
            "scripts/checks.json: no pin needs the exception for $address any more"
        }
    }
}

Export-ModuleMember -Function Get-WorkflowPin, Select-ChangedWorkflowPin, Get-WorkflowPinProblem
