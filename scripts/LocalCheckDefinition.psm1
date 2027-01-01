# What the local check of a repository consists of: the general parts, path rules and steps, and those that scripts/LocalCheckProject.psm1 of the project adds.
# docs/500-operations/030-local-check.md#the-project-module describes the module of the project.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckParts.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckSteps.psm1')

$script:ProjectPath = 'scripts/LocalCheckProject.psm1'
$script:ReservedPart = @('all', 'auto')
$script:TestChoice = @('None', 'Graph', 'All')
# The one general step that a project may allow to be skipped or leave out. Who changes a Dockerfile needs Docker anyway, and the others can run on every machine.
$script:SkippableStep = 'Script tests on Linux'
$script:Key = @{
    Project = @('Name', 'Part', 'Path', 'Step', 'Trigger', 'Publish', 'GitleaksConfiguration', 'MaySkip', 'LeaveOut')
    Part = @('Name', 'Needs', 'OnRequest')
    Path = @('Pattern', 'Exclude', 'Part', 'Test')
    Step = @('Name', 'Part', 'Action', 'MaySkip')
}

$script:GeneralPart = @(
    @{ Name = 'docs' }
    @{ Name = 'workflows' }
    @{ Name = 'powershell' }
    @{ Name = 'shell' }
    @{ Name = 'dockerfiles' }
    @{ Name = 'pester' }
    @{ Name = 'hooks' }
    @{ Name = 'linux' }
)

# A path takes the parts of every rule that matches it, so a rule of the project adds to these.
$script:GeneralPath = @(
    @{
        Pattern = 'scripts/Invoke-LocalCheck.ps1', 'scripts/LocalCheck*.psm1'
        Exclude = $script:ProjectPath
        Part = 'all'
        Test = 'All'
    }
    # Both can change every step, but only the tests that use the module or read the repository
    @{ Pattern = $script:ProjectPath, '.gitignore'; Part = 'all'; Test = 'Graph' }
    @{ Pattern = '.gitattributes'; Part = 'all'; Test = 'All' }
    @{ Pattern = '*.ps1', '*.psm1', '*.psd1'; Part = 'powershell' }
    @{ Pattern = '*.sh', '.githooks/*'; Part = 'shell' }
    @{ Pattern = 'scripts/Test-Shell.ps1', 'scripts/ShellScriptRule.psm1'; Part = 'shell' }
    @{ Pattern = 'Dockerfile', '*/Dockerfile', '*.Dockerfile', '.dockerignore', '*.dockerignore'; Part = 'dockerfiles' }
    @{ Pattern = 'scripts/*', 'tests/scripts/*', 'PSScriptAnalyzerSettings.psd1'; Test = 'Graph' }
    @{ Pattern = '.githooks/*', '.claude/hooks/*', 'tests/githooks/*'; Part = 'hooks' }
    @{ Pattern = 'scripts/tool-pins*.json'; Part = 'workflows', 'powershell', 'shell'; Test = 'All' }
    @{
        Pattern = @(
            '.github/workflows/*', '.github/actions/*', '.github/actionlint.*', '.github/dependabot.yml', '.github/zizmor.yml')
        Part = 'workflows'
    }
    @{ Pattern = '.github/*' }
    @{ Pattern = 'docs/*', '*.md', '.gitleaks.toml', '.gitleaksignore', '.vscode/*', '.devcontainer/*', '.claude/*', '.agents/*' }
)

function Stop-LocalCheckDefinition
{
    <#
    .SYNOPSIS
    Throws the error of a project module that cannot be used.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Message
    )

    throw [System.IO.InvalidDataException]::new("$script:ProjectPath $Message")
}

function Get-DefinitionValue
{
    <#
    .SYNOPSIS
    The values under a key of an entry as a list, empty when the entry lacks the key.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Entry,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if (-not $Entry.Contains($Name))
    {
        return @()
    }

    return @($Entry[$Name] | Where-Object { $null -ne $_ -and $_ -ne '' })
}

function Assert-DefinitionKey
{
    <#
    .SYNOPSIS
    Throws when an entry is no hashtable, holds an unknown key or lacks a required one.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [ValidateSet('Project', 'Part', 'Path', 'Step')]
        [string]$Kind,

        [Parameter(Mandatory)]
        [string[]]$Required
    )

    if ($InputObject -isnot [System.Collections.IDictionary])
    {
        Stop-LocalCheckDefinition "needs a hashtable for each $Kind."
    }
    foreach ($name in $InputObject.Keys)
    {
        if ($name -notin $script:Key[$Kind])
        {
            Stop-LocalCheckDefinition "has the unknown key $name in a $Kind. The keys are $($script:Key[$Kind] -join ', ')."
        }
    }
    foreach ($name in $Required)
    {
        if (@(Get-DefinitionValue -Entry $InputObject -Name $name).Count -eq 0)
        {
            Stop-LocalCheckDefinition "lacks the key $name in a $Kind."
        }
    }
}

function ConvertTo-DefinitionPart
{
    <#
    .SYNOPSIS
    The parts in the order of a run, the general ones first, each with its name, the parts that it needs and whether it runs only when it is named.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]]$Entries = @()
    )

    $parts = [System.Collections.Generic.List[pscustomobject]]::new()
    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($item in @($script:GeneralPart) + $Entries)
    {
        Assert-DefinitionKey -InputObject $item -Kind Part -Required 'Name'
        if ($item.Name -cnotmatch '^[a-z][a-z0-9-]*\z' -or $item.Name -in $script:ReservedPart)
        {
            Stop-LocalCheckDefinition "names a part '$($item.Name)'. A part has a name of lower-case letters, digits and hyphens, and $($script:ReservedPart -join ' and ') are taken."
        }
        if (-not $names.Add($item.Name))
        {
            Stop-LocalCheckDefinition "names the part $($item.Name), which exists already."
        }
        $parts.Add([pscustomobject]@{
                Name = $item.Name
                Needs = [string[]]@(Get-DefinitionValue -Entry $item -Name 'Needs')
                OnRequest = $item.Contains('OnRequest') -and [bool]$item.OnRequest
            })
    }
    foreach ($part in $parts)
    {
        foreach ($need in $part.Needs | Where-Object { $_ -notin $parts.Name })
        {
            Stop-LocalCheckDefinition "says that the part $($part.Name) needs $need, which is no part."
        }
    }

    return $parts.ToArray()
}

function ConvertTo-DefinitionPath
{
    <#
    .SYNOPSIS
    The path rules, the general ones first, each with its patterns, the patterns that it leaves out, its parts and how it chooses the Pester folders.
    .DESCRIPTION
    A rule whose parts run Pester folders and that chooses none takes every folder, because its step would pass without a test.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]]$Entries = @(),

        [Parameter(Mandatory)]
        [pscustomobject[]]$KnownPart
    )

    $automatic = @(Get-LocalCheckAutomaticPart -Definition ([pscustomobject]@{ Part = $KnownPart }))
    foreach ($item in @($script:GeneralPath) + $Entries)
    {
        Assert-DefinitionKey -InputObject $item -Kind Path -Required 'Pattern'
        $named = @(Get-DefinitionValue -Entry $item -Name 'Part')
        foreach ($name in $named | Where-Object { $_ -ne 'all' -and $_ -notin $automatic })
        {
            Stop-LocalCheckDefinition "gives the path $(@($item.Pattern)[0]) the part $name, which is no part that runs without being named."
        }
        $test = @(Get-DefinitionValue -Entry $item -Name 'Test')
        foreach ($choice in $test | Where-Object { $_ -notin $script:TestChoice -and $_ -notlike 'tests/scripts/*' })
        {
            Stop-LocalCheckDefinition "gives the path $(@($item.Pattern)[0]) the tests $choice. Test is $($script:TestChoice -join ', ') or folders of tests/scripts."
        }

        $parts = [string[]]@(if ('all' -in $named) { $automatic } else { $named })
        $test = @($test | Where-Object { $_ -ne 'None' })
        $brought = @(Add-LocalCheckRequiredPart -Definition ([pscustomobject]@{ Part = $KnownPart }) -Part $parts)
        if ($test.Count -eq 0 -and ('docs' -in $brought -or 'pester' -in $brought))
        {
            $test = @('All')
        }

        [pscustomobject]@{
            Pattern = [string[]]@(Get-DefinitionValue -Entry $item -Name 'Pattern')
            Exclude = [string[]]@(Get-DefinitionValue -Entry $item -Name 'Exclude')
            Part = $parts
            Test = [string[]]$test
        }
    }
}

function ConvertTo-DefinitionStep
{
    <#
    .SYNOPSIS
    The steps in the order of a run, the general ones first, each with its name, its part, its script block and the reason why it may be skipped.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]]$Entries = @(),

        [Parameter(Mandatory)]
        [pscustomobject[]]$KnownPart
    )

    $logs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($item in $Entries)
    {
        Assert-DefinitionKey -InputObject $item -Kind Step -Required 'Name', 'Action'
        if ($item.Action -isnot [scriptblock])
        {
            Stop-LocalCheckDefinition "needs a script block as the action of the step $($item.Name)."
        }
        # Two steps with one log would overwrite each other
        $log = ($item.Name -replace '[^A-Za-z0-9]+', '-').ToLowerInvariant() + '.log'
        if (-not $logs.Add($log))
        {
            Stop-LocalCheckDefinition "gives a second step the log $log, '$($item.Name)'. Only the letters and digits of a name count there."
        }
        $owner = @(Get-DefinitionValue -Entry $item -Name 'Part')
        if ($owner.Count -gt 1 -or @($owner | Where-Object { $_ -notin $KnownPart.Name }).Count -gt 0)
        {
            Stop-LocalCheckDefinition "gives the step $($item.Name) to '$($owner -join ', ')'. A step belongs to one part, or to none when it always runs."
        }
        $maySkip = if ($item.Contains('MaySkip')) { $item.MaySkip } else { '' }
        if ($maySkip -isnot [string])
        {
            Stop-LocalCheckDefinition "needs the reason as the text of MaySkip in the step $($item.Name)."
        }

        [pscustomobject]@{ Name = $item.Name; Part = "$owner"; Action = $item.Action; MaySkip = $maySkip; LogName = $log }
    }
}

function Get-GeneralStepEntry
{
    <#
    .SYNOPSIS
    The general steps, with the reason of the project on the step that it names in MaySkip or LeaveOut.
    .DESCRIPTION
    A step in MaySkip still runs where it can, and one in LeaveOut never runs and counts as a skip that is allowed.
    Another name than the one step that may be skipped throws, and so does a step in both.
    #>
    [OutputType([hashtable])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$MaySkip,

        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$LeaveOut
    )

    $marks = [ordered]@{ MaySkip = $MaySkip; LeaveOut = $LeaveOut }
    foreach ($key in $marks.Keys)
    {
        if ($marks[$key] -isnot [System.Collections.IDictionary])
        {
            Stop-LocalCheckDefinition "needs a hashtable from the name of a general step to the reason in $key."
        }
        foreach ($name in $marks[$key].Keys | Where-Object { $_ -ne $script:SkippableStep })
        {
            Stop-LocalCheckDefinition "names the step '$name' in $key. Of the general steps only '$script:SkippableStep' may be skipped or left out."
        }
    }
    foreach ($step in Get-LocalCheckGeneralStep)
    {
        if ($MaySkip.Contains($step.Name) -and $LeaveOut.Contains($step.Name))
        {
            Stop-LocalCheckDefinition "names the step '$($step.Name)' in MaySkip and in LeaveOut. A step that is left out is never skipped."
        }
        if ($MaySkip.Contains($step.Name))
        {
            $step.MaySkip = $MaySkip[$step.Name]
        }
        if ($LeaveOut.Contains($step.Name))
        {
            $reason = $LeaveOut[$step.Name]
            if ($reason -isnot [string] -or [string]::IsNullOrWhiteSpace($reason))
            {
                Stop-LocalCheckDefinition "needs the reason as the text of LeaveOut for the step $($step.Name)."
            }
            $step.MaySkip = $reason
            $step.Action = { throw [System.NotSupportedException]::new('the project leaves the step out') }
        }
        $step
    }
}

function New-LocalCheckDefinition
{
    <#
    .SYNOPSIS
    The definition of the local check from the hashtable of a project module.
    .DESCRIPTION
    The parts, path rules and steps of the project come after the general ones.
    A value that the local check cannot use throws an InvalidDataException that names it.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name, Part, Path, Step, Trigger, Publish and GitleaksConfiguration, which is empty when the project names no file.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$InputObject
    )

    Assert-DefinitionKey -InputObject $InputObject -Kind Project -Required 'Name'
    if ($InputObject.Name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*\z')
    {
        Stop-LocalCheckDefinition "has the name '$($InputObject.Name)'. The name becomes a part of folder names and holds letters, digits, dots, hyphens and underscores."
    }
    $trigger = if ($InputObject.Contains('Trigger')) { $InputObject.Trigger } else { @{} }
    if ($trigger -isnot [System.Collections.IDictionary])
    {
        Stop-LocalCheckDefinition 'needs a hashtable from the file name of a workflow to its events in Trigger.'
    }
    $publish = @(Get-DefinitionValue -Entry $InputObject -Name 'Publish')
    if (@($publish | Where-Object { $_ -isnot [string] -or $_ -cnotmatch '^[^/\\,\s]+\.ya?ml\z' }).Count -gt 0)
    {
        Stop-LocalCheckDefinition 'needs the file names of the workflows that publish or deploy in Publish, such as release.yml.'
    }

    $part = @(ConvertTo-DefinitionPart -Entries @(Get-DefinitionValue -Entry $InputObject -Name 'Part'))
    $maySkip = if ($InputObject.Contains('MaySkip')) { $InputObject.MaySkip } else { @{} }
    $leaveOut = if ($InputObject.Contains('LeaveOut')) { $InputObject.LeaveOut } else { @{} }
    $steps = @(Get-GeneralStepEntry -MaySkip $maySkip -LeaveOut $leaveOut) +
    @(Get-DefinitionValue -Entry $InputObject -Name 'Step')

    return [pscustomobject]@{
        Name = $InputObject.Name
        Part = [pscustomobject[]]$part
        Path = [pscustomobject[]]@(
            ConvertTo-DefinitionPath -Entries @(Get-DefinitionValue -Entry $InputObject -Name 'Path') -KnownPart $part)
        Step = [pscustomobject[]]@(ConvertTo-DefinitionStep -Entries $steps -KnownPart $part)
        Trigger = $trigger
        Publish = [string[]]$publish
        GitleaksConfiguration = "$(Get-DefinitionValue -Entry $InputObject -Name 'GitleaksConfiguration')"
    }
}

function Get-LocalCheckDefinition
{
    <#
    .SYNOPSIS
    The definition of the local check of a repository, from the function Get-LocalCheckProject of its scripts/LocalCheckProject.psm1.
    .DESCRIPTION
    A repository without the module throws, because a run without the steps of the project would pass and prove little.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name, Part, Path, Step, Trigger, Publish and GitleaksConfiguration, as New-LocalCheckDefinition returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $path = Join-Path $Root 'scripts/LocalCheckProject.psm1'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf))
    {
        Stop-LocalCheckDefinition 'is missing. It says what the local check runs for this project (docs/500-operations/030-local-check.md#the-project-module).'
    }
    $module = Import-Module $path -Force -PassThru
    if (-not $module.ExportedFunctions.ContainsKey('Get-LocalCheckProject'))
    {
        Stop-LocalCheckDefinition 'exports no function Get-LocalCheckProject.'
    }

    return New-LocalCheckDefinition -InputObject (& $module.ExportedFunctions['Get-LocalCheckProject'])
}

Export-ModuleMember -Function New-LocalCheckDefinition, Get-LocalCheckDefinition
