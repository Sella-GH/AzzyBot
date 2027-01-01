# The step of the local check that runs actionlint over the workflows, and the help for what actionlint does not know yet.
# docs/500-operations/030-local-check.md#the-general-steps describes the step.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckStorage.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckTools.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowTrigger.psm1')

# The keys of GitHub that the pinned actionlint takes for mistakes. A test fails when it knows one, and its line then goes.
$script:UnknownKey = @(
    # https://github.com/rhysd/actionlint/issues/657
    'unexpected key "queue" for "concurrency" section'
    # No issue names this key, and https://github.com/rhysd/actionlint/issues/719 asks whether the project goes on
    'unexpected key "cache-mode" for "(workflow|job)" section'
)
# $/ is the own repository at the commit that runs, and actionlint reads the inputs of such an action only at ./, which is as long
$script:OwnReference = [regex]::new('^(?<lead>\s*(?:-\s+)?["'']?uses["'']?\s*:\s*["'']?)\$/', 'CultureInvariant')
$script:StepList = [regex]::new('^\s*["'']?steps["'']?\s*:\s*(?:#.*)?\z', 'CultureInvariant')
$script:StepStart = [regex]::new('^\s*-\s+(?=\S)', 'CultureInvariant')
$script:BlockText = [regex]::new('^(?<lead>\s*(?:-\s+)*)(?:[^\s#].*:\s+)?[|>][+\-0-9]*\s*(?:#.*)?\z', 'CultureInvariant')
# The keys of the steps that run side by side (https://github.com/rhysd/actionlint/issues/693)
$script:ParallelKey = [regex]::new(
    '^(?<lead>\s*(?:-\s+)?)["'']?(?<key>background|wait|wait-all|cancel|parallel)["'']?\s*:', 'CultureInvariant')

function Test-LongRunStep
{
    <#
    .SYNOPSIS
    Whether a workflow has a run step with a block script of at least the given number of bytes.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [int]$Limit
    )

    $indent = -1
    $lines = [System.Collections.Generic.List[string]]::new()
    # The last line ends a script at the end of the file
    foreach ($line in [string[]][System.IO.File]::ReadAllLines($Path) + 'end:')
    {
        $lead = $line.Length - $line.TrimStart().Length
        if ($indent -ge 0 -and ($lead -gt $indent -or -not $line.Trim()))
        {
            $lines.Add($line)
            continue
        }
        if ($lines.Count -gt 0)
        {
            $margin = ($lines | Where-Object { $_.Trim() } | ForEach-Object { $_.Length - $_.TrimStart().Length } |
                    Measure-Object -Minimum).Minimum
            $script = @(foreach ($text in $lines) { $text.Length -gt $margin ? $text.Substring($margin) : '' }) -join "`n"
            if ([System.Text.Encoding]::UTF8.GetByteCount($script) -ge $Limit)
            {
                return $true
            }
            $lines.Clear()
        }
        $match = [regex]::Match($line, '^(?<lead>\s*(?:-\s+)?)["'']?run["'']?\s*:\s*[|>]')
        $indent = $match.Success ? $match.Groups['lead'].Length : -1
    }

    return $false
}

function ConvertTo-ActionlintStepKey
{
    <#
    .SYNOPSIS
    The line that stands for a key of the steps that run side by side.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Lead,

        [Parameter(Mandatory)]
        [string]$Key
    )

    if ($Key -cne 'background')
    {
        return "${Lead}run: 'true'"
    }

    # A step needs something behind its dash, and this key says only what holds without it
    return $Lead.Contains('-') ? "${Lead}continue-on-error: false" : ''
}

function ConvertTo-ActionlintWorkflow
{
    <#
    .SYNOPSIS
    The lines of a workflow in the form that actionlint knows, each with its number.
    .DESCRIPTION
    An action at $/ stands at ./, the key background is gone, and a step that waits for others or ends one has a script that does nothing.
    The steps of a group with parallel move to the left and become steps of the job, so only there a message names another column.
    A block text stays as it is, because a line in it only looks like a key or a step.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    # Each number is a column, and -1 stands for none
    $block = -1
    $value = -1
    $list = -1
    $step = -1
    $key = -1
    $group = -1
    $shift = 0
    $known = foreach ($line in $Lines)
    {
        $column = $line.Length - $line.TrimStart().Length
        if ($column -eq $line.Length)
        {
            ''
            continue
        }
        if ($block -ge 0 -and $column -gt $block)
        {
            $line.Substring($shift)
            continue
        }
        $block = -1
        $start = $script:StepStart.Match($line)
        # The ids of a wait can stand in the lines below it, also in the column of the key
        if ($value -ge 0 -and ($column -gt $value -or ($column -eq $value -and $start.Success)))
        {
            ''
            continue
        }
        $value = -1
        if ($line[$column] -eq '#')
        {
            $line
            continue
        }

        if ($group -ge 0 -and $column -le $group)
        {
            $step = $group
            $group = -1
            $shift = 0
        }
        if ($step -ge 0 -and ($column -lt $step -or ($column -eq $step -and -not $start.Success)))
        {
            $step = -1
            $key = -1
        }
        if ($step -lt 0 -and $start.Success -and $list -ge 0 -and $column -ge $list)
        {
            $step = $column
            if ($group -ge 0)
            {
                $shift = $column - $group
            }
        }
        $list = $script:StepList.IsMatch($line) -and $step -lt 0 ? $column : -1
        if ($start.Success -and $column -eq $step)
        {
            $key = $start.Length
        }

        $parallel = $script:ParallelKey.Match($line)
        $text = $line
        # An input of an action can have the same name, but it stands deeper than the keys of its step
        if ($parallel.Success -and $parallel.Groups['lead'].Length -eq $key)
        {
            $text = ConvertTo-ActionlintStepKey -Lead $parallel.Groups['lead'].Value -Key $parallel.Groups['key'].Value
            if ($parallel.Groups['key'].Value -ceq 'parallel')
            {
                $group = $step
                $list = $step
                $step = -1
                $key = -1
            }
            else
            {
                $value = $key
            }
        }
        $text = $script:OwnReference.Replace($text, '${lead}./')
        $text ? $text.Substring($shift) : ''

        $header = $script:BlockText.Match($line)
        if ($header.Success)
        {
            $block = $header.Groups['lead'].Length
        }
    }

    return [string[]]@($known)
}

function Copy-ActionlintSource
{
    <#
    .SYNOPSIS
    Copies the folder .github into an empty folder, with the workflows in the form that actionlint knows.
    .DESCRIPTION
    actionlint finds a project by its folder .git, so the copy gets an empty one.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$Destination
    )

    $null = New-Item -ItemType Directory -Path (Join-Path $Destination '.git')
    Copy-Item -LiteralPath (Join-Path $Root '.github') -Destination $Destination -Recurse
    foreach ($workflow in Get-WorkflowFile -Root $Destination)
    {
        $lines = @(ConvertTo-ActionlintWorkflow -Lines ([System.IO.File]::ReadAllLines($workflow.FullName)))
        [System.IO.File]::WriteAllLines($workflow.FullName, [string[]]$lines)
    }
}

function Invoke-ActionlintStep
{
    <#
    .SYNOPSIS
    actionlint over the workflows, with the pinned ShellCheck over their run steps.
    .DESCRIPTION
    It reads a copy of .github in which the forms that it does not know are replaced, and it runs in the folder of that copy, so a message names the path and the line of the original.
    actionlint writes a script into the pipe before it starts ShellCheck, so it waits for ever when the script does not fit (https://github.com/rhysd/actionlint/issues/763).
    A workflow with such a script goes through actionlint without ShellCheck, and the detail names it.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status and Detail.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log
    )

    # actionlint fails in a repository without a workflow
    if (@(Get-WorkflowFile -Root $Context.Root).Count -eq 0)
    {
        return New-StepResult -Status PASS -Detail 'no workflow'
    }
    $actionlint = Install-PinnedTool -Name actionlint
    $shellcheck = Install-PinnedTool -Name shellcheck
    # ShellCheck is the pinned one and pyflakes is turned off, so the result does not depend on what else is installed.
    # actionlint hands no option on to ShellCheck, so the variable switches the optional checks on, and it replaces what the machine sets.
    $environment = @{ SHELLCHECK_OPTS = '--enable=all' }
    $common = @('-pyflakes=') + @(foreach ($message in $script:UnknownKey) { "-ignore=$message" })
    # The pipe holds 4 KiB on Windows, up to 64 KiB on Linux and less on a busy Mac. actionlint puts a line of its own before the script.
    $limit = ($IsLinux ? 65536 : 4096) - 64

    $copy = Join-Path (Initialize-LocalCheckWorkDirectory) "local-check-workflows-$([guid]::NewGuid().ToString('N'))"
    $null = New-Item -ItemType Directory -Path $copy
    try
    {
        Copy-ActionlintSource -Root $Context.Root -Destination $copy
        $long = [System.Collections.Generic.List[string]]::new()
        $short = [System.Collections.Generic.List[string]]::new()
        foreach ($workflow in Get-WorkflowFile -Root $copy)
        {
            $list = (Test-LongRunStep -Path $workflow.FullName -Limit $limit) ? $long : $short
            $list.Add($workflow.Name)
        }
        Push-Location -LiteralPath $copy
        try
        {
            $codes = @(
                foreach ($group in @{ Tool = $shellcheck; Name = $short }, @{ Tool = ''; Name = $long })
                {
                    if ($group.Name.Count -eq 0) { continue }
                    $files = @(foreach ($name in $group.Name) { ".github/workflows/$name" })
                    $arguments = @("-shellcheck=$($group.Tool)") + $common + $files
                    Invoke-Logged $Log $actionlint $arguments -Environment $environment
                })
        }
        finally
        {
            Pop-Location
        }
    }
    finally
    {
        Remove-Item -LiteralPath $copy -Recurse -Force -ErrorAction Continue
    }

    $failed = @($codes | Where-Object { $_ -ne 0 }).Count -gt 0
    $detail = @(
        if ($failed) { 'findings in the log' }
        if ($long.Count -gt 0)
        {
            "without ShellCheck, because a script is too long for actionlint here: $($long -join ', ')"
        }
    ) -join ', '

    return New-StepResult -Status ($failed ? 'FAIL' : 'PASS') -Detail $detail
}

Export-ModuleMember -Function Invoke-ActionlintStep
