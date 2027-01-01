# The repeat of a run: which results of the earlier runs on a branch still count, what is left to run, and what the next run may keep of this one.
# LocalCheckResult.psm1 holds the file of the results, and docs/500-operations/100-repeat-of-the-local-check.md describes the rules.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckParts.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckPester.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckResult.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckStamp.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTestGraph.psm1')

$script:TestRoot = 'tests/scripts'

# A step can ask the web, for example for the known holes of a package, and its answer changes without a change of a file.
# A day is long enough for the corrections of one change.
$script:HoursKept = 24

# The local check and its tools, whose change can change every result. The import graph adds the modules that the entry point uses.
$script:EntryPoint = 'scripts/Invoke-LocalCheck.ps1'
# The container runs its tests with Invoke-ScriptTest.ps1, which only a line of shell text names, so the graph does not see it.
$script:OwnPattern = @(
    $script:EntryPoint
    'scripts/LocalCheck*'
    'scripts/Invoke-ScriptTest.ps1'
    'scripts/tool-pins*.json'
)

# The parts whose step runs test folders: the step, the property of the Pester plan with its folders, and the system on which they run
$script:TestPart = [ordered]@{
    docs = @{ Step = 'Documentation check tests'; Plan = 'Docs'; System = 'host' }
    pester = @{ Step = 'Pester'; Plan = 'Pester'; System = 'host' }
    linux = @{ Step = 'Script tests on Linux'; Plan = 'Linux'; System = 'linux' }
}

function Test-FolderOverlap
{
    <#
    .SYNOPSIS
    Whether a test folder is one of the others, holds one of them or lies in one.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Folder,

        [AllowEmptyCollection()]
        [string[]]$Other = @()
    )

    return @(Get-LocalCheckMissingFolder -Folders $Other -Needed $Folder).Count -eq 0 -or
    @(Get-LocalCheckMissingFolder -Folders $Folder -Needed $Other).Count -lt $Other.Count
}

function Test-OwnChange
{
    <#
    .SYNOPSIS
    Whether one of the changed paths belongs to the local check itself or to its tools.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [AllowEmptyCollection()]
        [string[]]$Changed = @()
    )

    foreach ($pattern in $script:OwnPattern)
    {
        if (@($Changed -like $pattern).Count -gt 0)
        {
            return $true
        }
    }
    $scripts = @($Changed -like 'scripts/*')
    if ($scripts.Count -eq 0)
    {
        return $false
    }
    $graph = Get-LocalCheckScriptGraph -Root $Root
    if (-not $graph.Valid -or -not $graph.Node.ContainsKey($script:EntryPoint))
    {
        return $true
    }
    $used = @(Get-LocalCheckUsedFile -Graph $graph -Paths $script:EntryPoint)

    return @($scripts | Where-Object { $_ -in $used }).Count -gt 0
}

function Get-ReadingFolder
{
    <#
    .SYNOPSIS
    The test folders that read the repository, themselves or through a file that they use, so that the import graph does not know all that they depend on.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        # The folders to look at
        [AllowEmptyCollection()]
        [string[]]$Folders = @()
    )

    if ($Folders.Count -eq 0)
    {
        return [string[]]@()
    }
    $graph = Get-LocalCheckScriptGraph -Root $Root
    if (-not $graph.Valid)
    {
        return $Folders
    }

    return [string[]]@(foreach ($folder in $Folders)
        {
            $files = @($graph.Node.Keys | Where-Object { $_ -like "$folder/*" })
            if ($files.Count -eq 0 -or
                $graph.ReadsRepository.Overlaps([string[]]@(Get-LocalCheckUsedFile -Graph $graph -Paths $files)))
            {
                $folder
            }
        })
}

function Get-StepName
{
    <#
    .SYNOPSIS
    The names of the steps of a part, in the order of a run.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Definition,

        [Parameter(Mandatory)]
        [string]$Name
    )

    return [string[]]@(foreach ($step in $Definition.Step) { if ($step.Part -eq $Name) { $step.Name } })
}

function Test-KnownCommit
{
    <#
    .SYNOPSIS
    Whether the clone still has a commit: git can delete one that no branch reaches any more.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Commit
    )

    return (Invoke-Git -Path $Root -ArgumentList @('cat-file', '-e', $Commit) -OnFailure Result).ExitCode -eq 0
}

function Get-BaseChange
{
    <#
    .SYNOPSIS
    The paths that a newer merge base changed and in which the branch still differs from it.
    .DESCRIPTION
    A step can read only the files of the change or compare them with the base.
    For these paths it would read or compare something else than in the last run, although the branch itself may not have touched them since.
    Every other path of the change was part of it in the last run too, with the same file in the base.
    It throws when git cannot compare the commits.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        # The merge base of the last run
        [Parameter(Mandatory)]
        [string]$From,

        # The merge base of this run
        [Parameter(Mandatory)]
        [string]$To,

        [Parameter(Mandatory)]
        [string]$Head
    )

    $paths = foreach ($pair in @($From, $To), @($To, $Head))
    {
        $comparison = @('diff', '--name-only', '--no-renames', '--ignore-submodules=none') + $pair + '--'
        [pscustomobject]@{ Name = @(Invoke-Git -Path $Root -ArgumentList $comparison -UnquotedPaths) }
    }

    return [string[]]@($paths[0].Name | Where-Object { $_ -cin $paths[1].Name })
}

function Select-ValidResult
{
    <#
    .SYNOPSIS
    The results that still count after a change: those of the last day that the change does not touch.
    .DESCRIPTION
    A part is touched too when the change names a part that it needs, because it works with the files that the other one makes.
    A test folder that reads the repository is touched by every change of a script or a test.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Part and Folder, entries of Get-LocalCheckResult.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Definition,

        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject]$Result,

        # What the change since the last run needs, from Get-LocalCheckChangeNeed
        [Parameter(Mandatory)]
        [pscustomobject]$Need,

        [Parameter(Mandatory)]
        [System.DateTimeOffset]$Now
    )

    # Counted from the run of the part itself, so that no chain of repeats carries a result on
    $oldest = $Now.AddHours(-$script:HoursKept)
    # A clock that was set back leaves results of the future
    $newest = $Now.AddHours(1)
    $isRecent = {
        param([pscustomobject]$entry)
        $entry.ranAt -gt $oldest -and $entry.ranAt -lt $newest
    }
    $parts = @(foreach ($entry in $Result.parts | Where-Object { & $isRecent $_ })
        {
            $needed = @(Add-LocalCheckRequiredPart -Definition $Definition -Part $entry.name)
            $steps = @(foreach ($step in $entry.steps) { $step.step }) -join "`n"
            $defined = (Get-StepName -Definition $Definition -Name $entry.name) -join "`n"
            if (@($needed | Where-Object { $_ -in $Need.Direct }).Count -eq 0 -and $steps -ceq $defined)
            {
                $entry
            }
        })
    # Where only documents ask for a folder, it does not run on Linux again
    $folders = @($Result.folders | Where-Object {
            (& $isRecent $_) -and
            (($_.system -eq 'linux' -and 'linux' -notin $Need.Part) -or
            -not (Test-FolderOverlap -Folder $_.name -Other $Need.Pester))
        })
    if (@($Need.Path | Where-Object { $_ -like 'scripts/*' -or $_ -like "$script:TestRoot/*" }).Count -gt 0)
    {
        $names = @(foreach ($entry in $folders) { $entry.name }) | Select-Object -Unique
        $reading = @(Get-ReadingFolder -Root $Root -Folders @($names))
        $folders = @($folders | Where-Object { $_.name -notin $reading })
    }

    return [pscustomobject]@{ Part = $parts; Folder = $folders }
}

function Get-LocalCheckRepeat
{
    <#
    .SYNOPSIS
    What is left to run of a request, after the results of the earlier runs on the branch that still count.
    .DESCRIPTION
    A part keeps its result when every step of it passed or was allowed to be skipped and nothing that it needs changed since, by the path rules that also choose the parts of a change.
    A test folder keeps its result in the same way, on this system and on Linux each by itself.
    A part that runs brings the parts that it needs, and a part that -Part names always runs.
    After a merge or a rebase, the files that the new merge base changed and in which the branch still differs from it count as changed too.
    Nothing is kept in CI, with Full, on a detached HEAD, with uncommitted changes, without readable results, with another base or version of a tool, after a change without a path rule and after a change of the local check or its tools.
    .PARAMETER Request
    The object of Resolve-LocalCheckRequest.
    .PARAMETER StateBefore
    The object of Get-LocalCheckState from before the run.
    .PARAMETER Strict
    A part with a skipped step runs again.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Part, the parts to run, Pester and Linux, the folders of tests/scripts to run on this system and on Linux, and Reason, why nothing is kept, or an empty text.
    Kept lists each kept part, with an empty Folder, and each kept folder of a part, both with Commit, on which it ran, and KeptRow holds the rows of the steps of the kept parts for the table.
    Branch, MergeBase, Version and Valid are for Clear-LocalCheckRepeat and Save-LocalCheckRepeat, and Branch is empty when the run saves nothing.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Definition,

        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Base,

        [Parameter(Mandatory)]
        [pscustomobject]$Request,

        [Parameter(Mandatory)]
        [pscustomobject]$StateBefore,

        [switch]$Strict,

        [switch]$Full,

        [System.DateTimeOffset]$Now = [System.TimeProvider]::System.GetUtcNow()
    )

    $repeat = [pscustomobject]@{
        Part = $Request.Part
        Pester = $Request.Pester
        Linux = $null
        Reason = ''
        Kept = @()
        KeptRow = @()
        Branch = ''
        MergeBase = ''
        Version = [string[]]@()
        Valid = [pscustomobject]@{ Part = @(); Folder = @() }
    }
    $branch = $StateBefore.Branch
    $mergeBase = $null -ne $Request.MergeBase ? $Request.MergeBase :
    (Get-LocalCheckMergeBase -Root $Root -Head $StateBefore.Head -Base $Base).Commit
    $repeat.Reason = if ($env:CI) { 'a run in CI starts from nothing' }
    elseif (-not $mergeBase) { "the merge base with $Base was not found" }
    elseif (-not $branch) { 'HEAD is detached' }
    elseif (-not $StateBefore.Clean) { 'the working tree holds uncommitted changes' }
    else { '' }
    if ($repeat.Reason)
    {
        return $repeat
    }
    $repeat.Branch = $branch
    $repeat.MergeBase = $mergeBase
    $repeat.Version = Get-LocalCheckVersion -Root $Root
    if ($Full)
    {
        $repeat.Reason = '-Full was given'
        return $repeat
    }

    $result = Get-LocalCheckResult -GitDirectory $StateBefore.GitDirectory -Branch $branch
    $repeat.Reason = if (-not $result) { 'the branch has no readable results of an earlier run' }
    elseif ($result.base -cne $Base) { "the last run compared with $($result.base) and not with $Base" }
    elseif ((@($result.versions) -join "`n") -cne ($repeat.Version -join "`n")) { 'a program has another version' }
    else { '' }
    if ($repeat.Reason)
    {
        return $repeat
    }
    $since = $result.head.Substring(0, 12)
    $comparison = @{ Definition = $Definition; Root = $Root; From = $result.head; To = $StateBefore.Head; Extra = @() }
    $need = $null
    if ($result.mergeBase -ceq $mergeBase)
    {
        $need = Get-LocalCheckChangeNeed @comparison
    }
    elseif (Test-KnownCommit -Root $Root -Commit $result.mergeBase)
    {
        $comparison.Extra = @(Get-BaseChange -Root $Root -From $result.mergeBase -To $mergeBase -Head $StateBefore.Head)
        $need = Get-LocalCheckChangeNeed @comparison
    }
    $repeat.Reason = if ($null -eq $need) { "git could not compare $since with this commit" }
    elseif (-not $need.Matched) { "a path without a rule changed since $since" }
    elseif (Test-OwnChange -Root $Root -Changed $need.Path) { "the local check or its tools changed since $since" }
    else { '' }
    if ($repeat.Reason)
    {
        return $repeat
    }

    $choice = @{ Definition = $Definition; Root = $Root }
    $repeat.Valid = Select-ValidResult @choice -Result $result -Need $need -Now $Now
    $chosen = Select-RepeatWork @choice -Request $Request -Valid $repeat.Valid -Strict:$Strict
    foreach ($property in $chosen.PSObject.Properties)
    {
        $repeat.($property.Name) = $property.Value
    }

    return $repeat
}

function Select-RepeatWork
{
    <#
    .SYNOPSIS
    What a repeat runs and what it keeps, from the results that still count.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Part, Pester, Linux, Kept and KeptRow, as Get-LocalCheckRepeat returns them.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Definition,

        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [pscustomobject]$Request,

        # The object of Select-ValidResult
        [Parameter(Mandatory)]
        [pscustomobject]$Valid,

        [switch]$Strict
    )

    $entryOfPart = @{}
    foreach ($entry in $Valid.Part)
    {
        if (-not $Strict -or @($entry.steps | Where-Object { $_.status -eq 'SKIP' }).Count -eq 0)
        {
            $entryOfPart[$entry.name] = $entry
        }
    }
    $isEvery = $script:TestRoot -in $Request.Pester
    $folders = @($isEvery ? (Get-LocalCheckTestFolderName -Root $Root) : $Request.Pester)
    # Without a list of the folders they run only together
    $isWhole = $isEvery -and $folders.Count -eq 0
    $asked = $isWhole ? $script:TestRoot : $folders
    $wanted = Get-LocalCheckPesterPlan -Root $Root -Part $Request.Part -Folders $asked

    $open = @{}
    $keptFolder = [System.Collections.Generic.List[pscustomobject]]::new()
    foreach ($name in $script:TestPart.Keys)
    {
        $open[$name] = @()
        if ($name -notin $Request.Part)
        {
            continue
        }
        $needed = @($wanted.($script:TestPart[$name].Plan))
        $passed = @($Valid.Folder | Where-Object { $_.system -eq $script:TestPart[$name].System })
        $passedName = @(foreach ($entry in $passed) { $entry.name })
        $open[$name] = @($name -in $Request.Named ? $needed :
            (Get-LocalCheckMissingFolder -Folders $passedName -Needed $needed))
        foreach ($folder in $needed | Where-Object { $_ -notin $open[$name] })
        {
            $entry = $passed | Where-Object {
                @(Get-LocalCheckMissingFolder -Folders $_.name -Needed $folder).Count -eq 0
            } | Select-Object -First 1
            $keptFolder.Add([pscustomobject]@{ Part = $name; Folder = $folder; Commit = $entry.commit })
        }
    }

    $running = @($Request.Part | Where-Object {
            $_ -in $Request.Named -or -not $entryOfPart.ContainsKey($_) -or
            ($open.Contains($_) -and $open[$_].Count -gt 0)
        })
    $running = @(Add-LocalCheckRequiredPart -Definition $Definition -Part $running)
    # The one name for all of them where all of them run, as in a run that keeps nothing
    $shorten = {
        param([string[]]$chosen, [string[]]$all)
        [string[]]@($isEvery -and $chosen.Count -eq $all.Count ? $script:TestRoot :
            ($chosen | Sort-Object -Culture 'en-US' -CaseSensitive -Unique))
    }
    $keptPart = @($Request.Part | Where-Object { $_ -notin $running } | ForEach-Object { $entryOfPart[$_] })
    $kept = @(
        foreach ($entry in $keptPart)
        {
            [pscustomobject]@{ Part = $entry.name; Folder = ''; Commit = $entry.commit }
        }
        $keptFolder
    )
    $keptRow = @(foreach ($entry in $keptPart)
        {
            foreach ($step in $entry.steps)
            {
                $source = "kept from $($entry.commit.Substring(0, 12))"
                [pscustomobject]@{
                    Step = $step.step
                    Status = $step.status
                    Seconds = 0.0
                    Detail = $step.detail ? "${source}: $($step.detail)" : $source
                    MaySkip = ($Definition.Step | Where-Object { $_.Name -eq $step.step }).MaySkip
                    FailedFile = $null
                }
            }
        })

    return [pscustomobject]@{
        Part = [string[]]$running
        Pester = [string[]]@(& $shorten (@($open.docs) + @($open.pester)) (@($wanted.Docs) + @($wanted.Pester)))
        Linux = [string[]]@(& $shorten $open.linux $wanted.Linux)
        Kept = $kept
        KeptRow = $keptRow
    }
}

function Format-LocalCheckRepeat
{
    <#
    .SYNOPSIS
    The lines that tell the reader of a run what it keeps, or why it keeps nothing.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Repeat
    )

    if ($Repeat.Reason)
    {
        return [string[]]@("Nothing is kept from an earlier run: $($Repeat.Reason).")
    }
    $parts = @(foreach ($entry in $Repeat.Kept | Where-Object { -not $_.Folder })
        {
            "$($entry.Part) ($($entry.Commit.Substring(0, 12)))"
        })
    $folders = @($Repeat.Kept | Where-Object { $_.Folder })
    $onLinux = @($folders | Where-Object { $_.Part -eq 'linux' }).Count

    return [string[]]@(
        if ($parts.Count -gt 0)
        {
            "Kept from earlier runs, each with its commit: $($parts -join ', ')"
        }
        if ($folders.Count -gt 0)
        {
            "Kept test folders: $($folders.Count - $onLinux) on this system and $onLinux on Linux"
        }
    )
}

function Get-PassedFolder
{
    <#
    .SYNOPSIS
    The test folders of a step that passed, by its row: all of them after a pass, those without a failed file after a failure, and none when the step cannot say which failed.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [string[]]$Folders = @(),

        [Parameter(Mandatory)]
        [AllowNull()]
        [pscustomobject]$StepRow
    )

    if ($StepRow -and $StepRow.Status -eq 'PASS')
    {
        return $Folders
    }
    if (-not $StepRow -or $StepRow.Status -ne 'FAIL' -or -not $StepRow.FailedFile)
    {
        return [string[]]@()
    }

    return [string[]]@($Folders | Where-Object { -not (Test-FolderOverlap -Folder $_ -Other $StepRow.FailedFile) })
}

function Get-RunFolder
{
    <#
    .SYNOPSIS
    The test folders that a part of the run takes, each by its name, or tests/scripts when they cannot be told apart.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $ran = @($Context.Pester.($script:TestPart[$Name].Plan))
    $every = @(if ($script:TestRoot -in $ran) { Get-LocalCheckTestFolderName -Root $Context.Root })
    if ($every.Count -eq 0)
    {
        return [string[]]$ran
    }

    return [string[]]@($every | Where-Object { $Name -ne 'pester' -or $_ -notin $Context.Pester.Exclude })
}

function Select-OtherResult
{
    <#
    .SYNOPSIS
    The results of earlier runs that still count and that this run does not replace.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Part and Folder, entries of Get-LocalCheckResult.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [pscustomobject]$Repeat
    )

    $folders = @($Repeat.Valid.Folder)
    foreach ($name in $script:TestPart.Keys | Where-Object { $_ -in $Context.Part })
    {
        $system = $script:TestPart[$name].System
        $ran = @(Get-RunFolder -Context $Context -Name $name)
        $folders = @($folders | Where-Object {
                $_.system -ne $system -or -not (Test-FolderOverlap -Folder $_.name -Other $ran)
            })
    }

    return [pscustomobject]@{
        Part = @($Repeat.Valid.Part | Where-Object { $_.name -notin $Context.Part })
        Folder = $folders
    }
}

function Clear-LocalCheckRepeat
{
    <#
    .SYNOPSIS
    Takes the results back that a run is about to replace, before its first step.
    .DESCRIPTION
    Otherwise an old pass would stay in force when the run fails and cannot save its own results, for example after Ctrl+C or with a file that a step left.
    It throws when the old file cannot be deleted, and it changes nothing in the cases in which Get-LocalCheckRepeat gives no branch.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [pscustomobject]$StateBefore,

        [Parameter(Mandatory)]
        [pscustomobject]$Repeat
    )

    if (-not $Repeat.Branch)
    {
        return
    }
    Remove-LocalCheckResult -GitDirectory $StateBefore.GitDirectory -Branch $Repeat.Branch
    $other = Select-OtherResult -Context $Context -Repeat $Repeat
    $saved = @{
        GitDirectory = $StateBefore.GitDirectory
        Branch = $Repeat.Branch
        Base = $Context.Base
        MergeBase = $Repeat.MergeBase
        Head = $StateBefore.Head
        Versions = $Repeat.Version
        PartResults = $other.Part
        FolderResults = $other.Folder
    }
    Save-LocalCheckResult @saved
}

function Save-LocalCheckRepeat
{
    <#
    .SYNOPSIS
    Saves what the next run on the branch may keep: what passed in this run, also when the run failed, and the results before it that still count.
    .DESCRIPTION
    It saves nothing when the working tree was not clean before and after the run, when HEAD or the branch changed, and in the cases in which Get-LocalCheckRepeat gives no branch.
    A part that passed, now or earlier, does not count when a part that it needs failed in this run, because it may have worked with old files.
    A part that waits for its name is never saved, because no path rule says when it has to run again.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [pscustomobject]$StateBefore,

        [Parameter(Mandatory)]
        [pscustomobject]$Repeat,

        # The rows of this run alone, without the kept ones
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Row
    )

    $root = $Context.Root
    if (-not $Repeat.Branch -or -not $StateBefore.Clean)
    {
        return
    }
    $after = Get-LocalCheckState -Root $root
    if (-not $after.Clean -or $after.Head -cne $StateBefore.Head -or $after.Branch -cne $Repeat.Branch)
    {
        return
    }

    $definition = $Context.Definition
    $ranAt = $Context.RunStart.ToUniversalTime().ToString('o')
    $rowOfStep = @{}
    foreach ($entry in $Row)
    {
        $rowOfStep[$entry.Step] = $entry
    }
    $good = @($Context.Part | Where-Object {
            $rows = @(foreach ($step in Get-StepName -Definition $definition -Name $_) { $rowOfStep[$step] })
            @($rows | Where-Object {
                    -not $_ -or ($_.Status -ne 'PASS' -and -not ($_.Status -eq 'SKIP' -and $_.MaySkip))
                }).Count -eq 0
        })
    $automatic = @(Get-LocalCheckAutomaticPart -Definition $definition)
    $other = Select-OtherResult -Context $Context -Repeat $Repeat
    $bad = @($Context.Part | Where-Object { $_ -notin $good })
    $parts = @(
        foreach ($entry in $other.Part)
        {
            $needed = @(Add-LocalCheckRequiredPart -Definition $definition -Part $entry.name)
            if (@($needed | Where-Object { $_ -in $bad }).Count -eq 0)
            {
                $entry
            }
        }
        foreach ($name in $good | Where-Object { $_ -in $automatic })
        {
            $needed = @(Add-LocalCheckRequiredPart -Definition $definition -Part $name)
            if (@($needed | Where-Object { $_ -notin $good }).Count -gt 0)
            {
                continue
            }
            [pscustomobject]@{
                name = $name
                commit = $after.Head
                ranAt = $ranAt
                steps = @(foreach ($step in Get-StepName -Definition $definition -Name $name)
                    {
                        $entry = $rowOfStep[$step]
                        [ordered]@{ step = $step; status = $entry.Status; detail = $entry.Detail }
                    })
            }
        }
    )

    $folders = @(
        $other.Folder
        foreach ($name in $script:TestPart.Keys | Where-Object { $_ -in $Context.Part })
        {
            $test = $script:TestPart[$name]
            # The one name for all of them would also stand for the folders that another step runs
            $ran = @(Get-RunFolder -Context $Context -Name $name | Where-Object { $_ -ne $script:TestRoot })
            foreach ($folder in Get-PassedFolder -Folders $ran -StepRow $rowOfStep[$test.Step])
            {
                [pscustomobject]@{ name = $folder; system = $test.System; commit = $after.Head; ranAt = $ranAt }
            }
        }
    )

    $saved = @{
        GitDirectory = $after.GitDirectory
        Branch = $Repeat.Branch
        Base = $Context.Base
        MergeBase = $Repeat.MergeBase
        Head = $after.Head
        Versions = $Repeat.Version
        PartResults = $parts
        FolderResults = $folders
    }
    Save-LocalCheckResult @saved
}

Export-ModuleMember -Function Get-LocalCheckRepeat, Format-LocalCheckRepeat, Clear-LocalCheckRepeat,
Save-LocalCheckRepeat
