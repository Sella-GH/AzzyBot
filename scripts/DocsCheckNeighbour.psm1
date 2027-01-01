# The neighbours rule of the documentation check: the links and the paths in code that lead into another repository beside this one.
# docs/500-operations/160-documentation-check.md#the-links-into-neighbouring-repositories describes it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckLinks.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitOrigin.psm1')
Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')

$script:ConfigurationPath = 'scripts/checks.json'
$script:Address = [regex]::new(
    '^https://github\.com/(?<Repository>[^/?#]+/[^/?#]+)/(?:blob|tree)/(?-i:main)(?:/(?<File>[^?#]*))?(?:\?[^#]*)?(?:#(?<Anchor>.*))?\z',
    'CultureInvariant, IgnoreCase')
$script:CodeSpan = [regex]::new((Get-MarkdownCodeSpanPattern), 'CultureInvariant')
$script:PathOption = [System.Text.RegularExpressions.RegexOptions]'CultureInvariant, IgnoreCase'
$script:Space = [regex]::new('\s+', 'CultureInvariant')
# What follows a path in code: the commit of an action, an anchor, or a line with its column, the end of its range or the text that a search found there
$script:Suffix = [regex]::new('(?:[@#].*|:[0-9]+(?:[-,:].*)?)\z', 'CultureInvariant')
$script:Placeholder = [regex]::new('[<>*?{}$%\u2026]|\.\.\.', 'CultureInvariant')
# The anchor of a line of the source of a page, which is no heading
$script:LineAnchor = [regex]::new('^L[0-9]+', 'CultureInvariant')

function Get-DocsCheckNeighbourBase
{
    <#
    .SYNOPSIS
    The folder that holds the neighbours: the one beside the repository, also for a linked worktree, which can lie anywhere.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $question = @('rev-parse', '--path-format=absolute', '--git-common-dir')
    $common = @(Invoke-Git -Path $Root -ArgumentList $question -OnFailure Null) |
        Select-Object -First 1
    $isClone = $common -and [System.IO.Path]::GetFileName($common) -ceq '.git'
    $checkout = $isClone ? [System.IO.Path]::GetDirectoryName($common) : $Root

    return [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($checkout))
}

function Resolve-DocsCheckNeighbour
{
    <#
    .SYNOPSIS
    The repositories whose links are followed: the neighbours with their folders, and this repository itself with its own.
    .DESCRIPTION
    Names are the entries of documentation.neighbours, each as owner/name.
    Paths are entries of the form name=folder for a neighbour that is read from another folder than the one beside this repository, and commas may join them.
    An entry of another form, for no neighbour or with a folder that does not exist throws.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with FullName, the owner/name, Name, Folder, and IsFound, whether the folder exists.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string[]]$Names,

        [AllowEmptyCollection()]
        [string[]]$Paths = @()
    )

    $given = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    # pwsh -File passes a list as one string
    foreach ($entry in @($Paths -split ',' | Where-Object { $_ -ne '' }))
    {
        $name, $folder = $entry -split '=', 2
        if (-not $folder)
        {
            throw "-NeighbourPath takes <name>=<folder>, and `"$entry`" has another form"
        }
        if (@($Names | Where-Object { $_.Split('/')[1] -eq $name }).Count -eq 0)
        {
            throw "-NeighbourPath names $name, which is no neighbour in $script:ConfigurationPath"
        }
        $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($folder)
        if (-not [System.IO.Directory]::Exists($full))
        {
            throw "-NeighbourPath names the folder $full, which does not exist"
        }
        $given[$name] = $full
    }

    $own = Get-OriginRepository -Root $Root
    if ($own)
    {
        [pscustomobject]@{ FullName = $own; Name = $own.Split('/')[1]; Folder = $Root; IsFound = $true }
    }
    $base = Get-DocsCheckNeighbourBase -Root $Root
    foreach ($fullName in @($Names | Where-Object { $_ -ne $own }))
    {
        $name = $fullName.Split('/')[1]
        $folder = $given.ContainsKey($name) ? $given[$name] : [System.IO.Path]::Combine($base, $name)
        [pscustomobject]@{
            FullName = $fullName
            Name = $name
            Folder = $folder
            IsFound = [System.IO.Directory]::Exists($folder)
        }
    }
}

function Get-DocsCheckNeighbourLink
{
    <#
    .SYNOPSIS
    The links of a document to the branch main of a neighbour on GitHub.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Raw, the text of the link, Neighbour, File, a path in it, and Anchor.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [pscustomobject[]]$Repositories
    )

    foreach ($link in Get-DocsCheckLink -Document $Document)
    {
        $raw = $link.Target.Trim('<', '>', ' ')
        $address = $script:Address.Match($raw)
        if (-not $address.Success)
        {
            continue
        }
        $fullName = $address.Groups['Repository'].Value
        $neighbour = $Repositories | Where-Object { $_.FullName -eq $fullName } | Select-Object -First 1
        if ($null -ne $neighbour)
        {
            [pscustomobject]@{
                Line = $link.Line
                Raw = $raw
                Neighbour = $neighbour
                File = Join-DocsCheckPosixPath -Base '' -Path (
                    [System.Uri]::UnescapeDataString($address.Groups['File'].Value))
                Anchor = [System.Uri]::UnescapeDataString($address.Groups['Anchor'].Value)
            }
        }
    }
}

function Get-DocsCheckNeighbourPath
{
    <#
    .SYNOPSIS
    The paths into a neighbour in the inline code and the code blocks of a document.
    .DESCRIPTION
    A path has the form ../name/path, owner/name/path or name/path.
    The last one is skipped when this repository has an entry of that name in its root, and a path with a placeholder is skipped in every form.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Raw, the text of the path, Neighbour, File, a path in it, and Anchor, which is empty.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [pscustomobject[]]$Repositories,

        [Parameter(Mandatory)]
        [string]$Root
    )

    # Most lines name no neighbour, and splitting each of them into words takes seconds in a large repository
    $names = [regex]::new(
        "(?:$(@(foreach ($neighbour in $Repositories) { [regex]::Escape($neighbour.Name) }) -join '|'))/",
        'CultureInvariant, IgnoreCase')
    for ($i = $Document.BodyStart; $i -lt $Document.Lines.Length; $i++)
    {
        $line = $Document.Lines[$i]
        if (-not $names.IsMatch($line))
        {
            continue
        }
        $code = $Document.Kind[$i] -ceq 'fence' ? $line :
        (@(foreach ($span in $script:CodeSpan.Matches($line)) { $span.Value.Trim('`') }) -join ' ')
        foreach ($token in $script:Space.Split($code))
        {
            $raw = $token.TrimStart('(', '"', "'", '[').TrimEnd(')', '"', "'", ',', ';', '.', ':', ']')
            $path = $script:Suffix.Replace($raw, '')
            # owner/name goes first, because an owner can have a repository of the same name as its own
            $named = @($Repositories | Where-Object { $path -match "^$([regex]::Escape($_.FullName))/" })
            foreach ($neighbour in $named + $Repositories)
            {
                $owner, $name = $neighbour.FullName.Split('/')
                $form = "^(?<Prefix>\.\./|$([regex]::Escape($owner))/)?$([regex]::Escape($name))/(?<File>.+)\z"
                $into = [regex]::Match($path, $form, $script:PathOption)
                if (-not $into.Success)
                {
                    continue
                }
                $file = Join-DocsCheckPosixPath -Base '' -Path $into.Groups['File'].Value
                $isOwnFolder = -not $into.Groups['Prefix'].Success -and
                [System.IO.Path]::Exists([System.IO.Path]::Combine($Root, $name))
                if (-not $isOwnFolder -and -not $script:Placeholder.IsMatch($file))
                {
                    [pscustomobject]@{ Line = $i + 1; Raw = $raw; Neighbour = $neighbour; File = $file; Anchor = '' }
                }
                break
            }
        }
    }
}

function Get-DocsCheckNeighbourResult
{
    <#
    .SYNOPSIS
    Checks the links and the paths of the documents into the neighbours: a missing target, a wrong letter case and an anchor that does not exist.
    .DESCRIPTION
    Repositories is what Resolve-DocsCheckNeighbour returns.
    What leads into a neighbour whose folder does not exist cannot be checked, so a notice names the neighbour and Unchecked counts it.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Findings and Notices, each with Path, Line, Rule and Message, and Unchecked.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$Documents,

        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject[]]$Repositories
    )

    $cache = @{}
    $unchecked = @{}
    foreach ($neighbour in $Repositories)
    {
        $cache[$neighbour.FullName] = New-DocsCheckTargetCache
        $unchecked[$neighbour.FullName] = 0
    }

    $findings = foreach ($doc in $Documents)
    {
        $targets = @(Get-DocsCheckNeighbourLink -Document $doc -Repositories $Repositories) +
        @(Get-DocsCheckNeighbourPath -Document $doc -Repositories $Repositories -Root $Root)
        foreach ($target in $targets)
        {
            $neighbour = $target.Neighbour
            if (-not $neighbour.IsFound)
            {
                $unchecked[$neighbour.FullName]++
                continue
            }
            $question = @{
                Root = $neighbour.Folder
                RelativePath = $target.File
                Anchor = $script:LineAnchor.IsMatch($target.Anchor) ? '' : $target.Anchor
                TargetCache = $cache[$neighbour.FullName]
            }
            $message = switch (Get-DocsCheckTargetProblem @question)
            {
                'outside' { "`"$($target.Raw)`" leaves $($neighbour.FullName)" }
                'missing' { "`"$($target.Raw)`" does not exist in $($neighbour.FullName) (the letter case counts)" }
                'anchor' { "anchor `"#$($target.Anchor)`" not found in $($target.File) of $($neighbour.FullName)" }
            }
            if ($message)
            {
                New-DocsCheckFinding -Path $doc.Path -LineNumber $target.Line -Rule 'neighbours' -Message $message
            }
        }
    }
    $notices = foreach ($neighbour in @($Repositories | Where-Object { $unchecked[$_.FullName] -gt 0 }))
    {
        $notice = @{
            Path = $script:ConfigurationPath
            LineNumber = 1
            Rule = 'neighbours'
            Message = "notice: $($unchecked[$neighbour.FullName]) link(s) and path(s) into $($neighbour.FullName) were not checked, because $($neighbour.Folder) does not exist"
        }
        New-DocsCheckFinding @notice
    }

    return [pscustomobject]@{
        Findings = [pscustomobject[]]@($findings)
        Notices = [pscustomobject[]]@($notices)
        Unchecked = [int]($unchecked.Values | Measure-Object -Sum).Sum
    }
}

Export-ModuleMember -Function Resolve-DocsCheckNeighbour, Get-DocsCheckNeighbourResult
