# The Pester tests of the local check: which folders of tests/scripts belong to the part docs, how a run splits the folders between its two steps, and the run of test files side by side.
# docs/500-operations/030-local-check.md describes the parts docs, pester and linux.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckCommon.psm1')
Import-Module (Join-Path $PSScriptRoot 'PinnedModule.psm1')

$script:TestRoot = 'tests/scripts'

# The folders of the tests of the documentation check and of the checks of the pull request text, as names with wildcards.
# The part docs runs them, and the part pester runs every other folder.
$script:DocsFolderPattern = @(
    'AttributionCheck', 'CheckConfiguration', 'DocsCheck*', 'DocsCoverageCheck', 'FrameworkFirstCheck',
    'MarkdownProse', 'PathGlob', 'PullRequestCheck', 'Test-Documentation', 'TitleLengthCheck'
)

function Test-LocalCheckDocsFolder
{
    <#
    .SYNOPSIS
    Whether a folder of tests/scripts belongs to the part docs.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Folder
    )

    return @($script:DocsFolderPattern | Where-Object { $Folder -like "$script:TestRoot/$_" }).Count -gt 0
}

function Get-LocalCheckDocsTestPath
{
    <#
    .SYNOPSIS
    The folders of tests/scripts in a repository that the part docs runs.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $folders = @(Get-ChildItem -LiteralPath (Join-Path $Root $script:TestRoot) -Directory -ErrorAction Ignore |
            ForEach-Object { "$script:TestRoot/$($_.Name)" } | Sort-Object -Culture 'en-US' -CaseSensitive)

    return [string[]]@($folders | Where-Object { Test-LocalCheckDocsFolder -Folder $_ })
}

function Get-LocalCheckTestFolderName
{
    <#
    .SYNOPSIS
    The folders of tests/scripts in a repository that hold a test file, or none when a test file lies in tests/scripts itself, because it runs only with all of them.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $testRoot = Join-Path $Root $script:TestRoot
    $files = @(Get-ChildItem -LiteralPath $testRoot -Filter '*.Tests.ps1' -File -Recurse -ErrorAction Ignore)
    $names = @(foreach ($file in $files)
        {
            @([System.IO.Path]::GetRelativePath($testRoot, $file.DirectoryName) -split '[\\/]')[0]
        })
    if ('.' -in $names)
    {
        return [string[]]@()
    }

    return [string[]]@($names | Sort-Object -Culture 'en-US' -CaseSensitive -Unique |
            ForEach-Object { "$script:TestRoot/$_" })
}

function Get-LocalCheckFolderPart
{
    <#
    .SYNOPSIS
    The parts that run a set of Pester folders: docs for a folder of the documentation check, pester for every other folder, both for tests/scripts, and linux for any folder.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [string[]]$Folders = @()
    )

    $all = $script:TestRoot -in $Folders
    $part = [System.Collections.Generic.List[string]]::new()
    if ($all -or @($Folders | Where-Object { Test-LocalCheckDocsFolder -Folder $_ }).Count -gt 0)
    {
        $part.Add('docs')
    }
    if ($all -or @($Folders | Where-Object { -not (Test-LocalCheckDocsFolder -Folder $_) }).Count -gt 0)
    {
        $part.Add('pester')
    }
    if ($part.Count -gt 0)
    {
        $part.Add('linux')
    }

    return [string[]]$part
}

function Get-LocalCheckPesterPlan
{
    <#
    .SYNOPSIS
    The Pester folders that the steps of a run take, and the folders that the run covers.
    .DESCRIPTION
    Folders is the list of folders that the change needs, tests/scripts for all of them.
    The step Pester leaves the folders of the documentation check out when the part docs runs them.
    LinuxFolders is the list for the step on Linux when it differs from that of the other two.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Docs, the folders of the step Documentation check tests, Pester and Exclude, the folders and the left-out folders of the step Pester, Ran, the folders that both steps cover together, and Linux, the folders of the step on Linux.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Part,

        [AllowEmptyCollection()]
        [string[]]$Folders = @($script:TestRoot),

        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$LinuxFolders = $null
    )

    $all = $script:TestRoot -in $Folders
    $docsRun = @()
    $pesterRun = @()
    $exclude = @()
    if ('docs' -in $Part)
    {
        $docsRun = if ($all) { @(Get-LocalCheckDocsTestPath -Root $Root) }
        else { @($Folders | Where-Object { Test-LocalCheckDocsFolder -Folder $_ }) }
    }
    if ('pester' -in $Part)
    {
        if ($all)
        {
            $pesterRun = @($script:TestRoot)
            $exclude = @($docsRun)
        }
        else
        {
            $pesterRun = @($Folders | Where-Object { $_ -notin $docsRun })
        }
    }
    $ran = if ($script:TestRoot -in $pesterRun) { @($script:TestRoot) }
    else { @(@($docsRun) + @($pesterRun) | Sort-Object -Culture 'en-US' -CaseSensitive -Unique) }

    return [pscustomobject]@{
        Docs = [string[]]@($docsRun)
        Pester = [string[]]@($pesterRun)
        Exclude = [string[]]@($exclude)
        Ran = [string[]]@($ran)
        Linux = [string[]]@($null -eq $LinuxFolders ? $ran : $LinuxFolders)
    }
}

function Get-LocalCheckMissingFolder
{
    <#
    .SYNOPSIS
    The needed Pester folders that a set of folders lacks.
    .DESCRIPTION
    A folder covers itself and the folders under it, so tests/scripts covers every folder, but only tests/scripts covers tests/scripts.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [string[]]$Folders = @(),

        [AllowEmptyCollection()]
        [string[]]$Needed = @()
    )

    $missing = foreach ($need in $Needed)
    {
        if (@($Folders | Where-Object { $need -eq $_ -or $need -match "^$([regex]::Escape($_))/" }).Count -eq 0)
        {
            $need
        }
    }

    return [string[]]@($missing)
}

function Get-LocalCheckPesterCommand
{
    <#
    .SYNOPSIS
    The command of a child pwsh that runs the Pester tests under full paths with the pinned Pester.
    .DESCRIPTION
    The command prints "Pester result: <n> passed, <n> failed, <n> skipped" after the run, and counts an inconclusive test as skipped.
    A test that uses an assertion of the form before Pester 6, such as Should -Be, fails.
    The names of the failed tests, ten at most and each with the first line of its error, follow as its last lines.
    The child ends with 0 or 1, because the number of failed tests, which Pester gives itself, is 0 for 256 of them on Linux and macOS.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Version,

        [Parameter(Mandatory)]
        [string[]]$Paths,

        [AllowEmptyCollection()]
        [string[]]$ExcludePath = @()
    )

    $list = {
        param([string[]]$Folder)

        $literal = foreach ($name in $Folder | Where-Object { $_ })
        {
            "'$([System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($name))'"
        }
        "@($($literal -join ', '))"
    }

    return "Import-Module Pester -RequiredVersion $Version; `$c = New-PesterConfiguration; `$c.Run.Path = $(& $list $Paths); `$c.Run.ExcludePath = $(& $list $ExcludePath); `$c.Run.PassThru = `$true; `$c.Output.Verbosity = 'Normal'; `$c.Should.ErrorAction = 'Continue'; `$c.Should.DisableV5 = `$true; `$r = Invoke-Pester -Configuration `$c; 'Pester result: {0} passed, {1} failed, {2} skipped' -f `$r.PassedCount, `$r.FailedCount, (`$r.SkippedCount + `$r.InconclusiveCount); if (`$r.Result -ne 'Passed') { `$r.Failed | Select-Object -First 10 | ForEach-Object { 'Failed: ' + `$_.ExpandedPath + ' - ' + ([string](`$_.ErrorRecord | Select-Object -First 1) -split '\r?\n')[0] }; exit 1 }"
}

function Read-PesterDuration
{
    [OutputType([System.Collections.Generic.Dictionary[string, double]])]
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$TimesPath = ''
    )

    $seconds = [System.Collections.Generic.Dictionary[string, double]]::new([System.StringComparer]::Ordinal)
    if (-not $TimesPath -or -not (Test-Path -LiteralPath $TimesPath -PathType Leaf))
    {
        return $seconds
    }
    try
    {
        $data = [System.IO.File]::ReadAllText($TimesPath) | ConvertFrom-Json -AsHashtable
    }
    catch [System.ArgumentException], [System.IO.IOException], [System.UnauthorizedAccessException]
    {
        # A broken or locked file of times only costs the order
        return $seconds
    }
    if ($data -is [System.Collections.IDictionary])
    {
        foreach ($entry in $data.GetEnumerator())
        {
            if ($entry.Value -is [double] -or $entry.Value -is [long])
            {
                $seconds[$entry.Key] = $entry.Value
            }
        }
    }

    return $seconds
}

function Save-PesterDuration
{
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$TimesPath,

        [Parameter(Mandatory)]
        [System.Collections.Generic.Dictionary[string, double]]$Duration
    )

    $kept = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
    foreach ($name in $Duration.Keys | Sort-Object -Culture 'en-US' -CaseSensitive)
    {
        if (Test-Path -LiteralPath (Join-Path $Root $name) -PathType Leaf)
        {
            $kept[$name] = $Duration[$name]
        }
    }
    # Written beside the file and then moved, so that a run at the same time never reads half of it
    $temporary = "$TimesPath.$([guid]::NewGuid().ToString('N')).tmp"
    try
    {
        $null = [System.IO.Directory]::CreateDirectory((Split-Path -Parent $TimesPath))
        [System.IO.File]::WriteAllText($temporary, (ConvertTo-Json -InputObject $kept -Depth 1))
        [System.IO.File]::Move($temporary, $TimesPath, $true)
    }
    catch [System.IO.IOException], [System.UnauthorizedAccessException]
    {
        # Times that cannot be written only cost the order of the next run
        Write-Verbose "The times of the test files were not written: $($_.Exception.Message)"
        if (Test-Path -LiteralPath $temporary)
        {
            Remove-Item -LiteralPath $temporary -Force -ErrorAction Continue
        }
    }
}

function Invoke-PesterFile
{
    <#
    .SYNOPSIS
    Runs Pester test files side by side, each in a child pwsh of its own with the pinned Pester, and returns the result of each file as it ends.
    .DESCRIPTION
    The files that took longest the last time start first, so that none of them runs alone at the end.
    A file without a time starts before those, the larger one first.
    A file failed when Problem is not empty: it ran out of time, it ended without a result or with another exit code than 0, or no test ran.
    No test is no failure in a file with -AllowNullOrEmptyForEach, which says that its list may be empty.
    Pester has to be installed.
    .PARAMETER Paths
    The test files, absolute or relative to Root, which is also the folder that each child starts in.
    .PARAMETER PowerShellPath
    The pwsh of the children, the one that runs this function by default.
    .PARAMETER ThrottleLimit
    The number of files that run at once, at most 8 and at most a third of the logical processors by default.
    .PARAMETER TimeoutSeconds
    The time that one file may take, after which its process tree is killed.
    .PARAMETER TimesPath
    The JSON file with the seconds of each file, which gives the order and takes the times of this run.
    Without it, or when it is missing, broken or not writable, only the order is lost.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name, the path from Root with slashes, ExitCode, Line, the non-empty lines of the output, Count with Passed, Failed and Skipped, or $null without a result, Seconds, TimedOut, Problem, why the file failed or an empty text, and Failure, the lines that name what failed.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Paths,

        [string]$PowerShellPath = (Get-PowerShellPath),

        [ValidateRange('Positive')]
        [int]$ThrottleLimit = [math]::Max(1, [math]::Min(8, [math]::Floor([System.Environment]::ProcessorCount / 3))),

        [ValidateRange('Positive')]
        [int]$TimeoutSeconds = 600,

        [string]$TimesPath = ''
    )

    $version = Get-PinnedModuleVersion -Name Pester
    $seconds = Read-PesterDuration -TimesPath $TimesPath
    $runs = @(foreach ($path in $Paths)
        {
            # Combine takes a full path as it is
            $file = [System.IO.FileInfo]::new([System.IO.Path]::Combine($Root, $path))
            [pscustomobject]@{
                Name = [System.IO.Path]::GetRelativePath($Root, $file.FullName).Replace('\', '/')
                Path = $file.FullName
                Size = $file.Length
                # The bytes of a pipe are read as UTF-8
                Command = "[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new(`$false); $(Get-LocalCheckPesterCommand -Version $version -Paths $file.FullName)"
            }
        })
    $order = @($runs | Sort-Object -Property @(
            @{ Expression = { $seconds.ContainsKey($_.Name) } }
            @{ Expression = { $seconds.ContainsKey($_.Name) ? $seconds[$_.Name] : $_.Size }; Descending = $true }
            'Name'
        ))

    $module = Join-Path $PSScriptRoot 'ProcessRunner.psm1'
    $order | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
        Set-StrictMode -Version Latest
        $ErrorActionPreference = 'Stop'
        Import-Module $using:module
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        $request = @{
            FilePath = $using:PowerShellPath
            ArgumentList = @('-NoProfile', '-NonInteractive', '-Command', $_.Command)
            WorkingDirectory = $using:Root
            TimeoutSeconds = $using:TimeoutSeconds
            OwnConsole = $true
        }
        $run = Invoke-Process @request
        [pscustomobject]@{
            Name = $_.Name
            Path = $_.Path
            ExitCode = $run.ExitCode
            Line = $run.Lines
            Seconds = [math]::Round($watch.Elapsed.TotalSeconds, 1)
            TimedOut = $run.TimedOut
        }
    } | ForEach-Object {
        $count = $null
        $failure = [System.Collections.Generic.List[string]]::new()
        foreach ($line in $_.Line)
        {
            # A test can print such a line itself, so the last one counts
            if ($line -cmatch '^Pester result: ([0-9]+) passed, ([0-9]+) failed, ([0-9]+) skipped\z')
            {
                $count = [pscustomobject]@{
                    Passed = [int]$Matches[1]
                    Failed = [int]$Matches[2]
                    Skipped = [int]$Matches[3]
                }
                $failure.Clear()
            }
            elseif ($line -cmatch '^Failed: ')
            {
                $failure.Add($line)
            }
        }
        $problem = if ($_.TimedOut)
        {
            "ran out of time after $TimeoutSeconds seconds"
        }
        elseif (-not $count)
        {
            "ended without a result, exit code $($_.ExitCode)"
        }
        elseif ($_.ExitCode -ne 0)
        {
            "exit code $($_.ExitCode)"
        }
        elseif ($count.Passed + $count.Failed + $count.Skipped -eq 0 -and
            [System.IO.File]::ReadAllText($_.Path) -notmatch '-AllowNullOrEmptyForEach\b')
        {
            'no test ran'
        }
        else
        {
            ''
        }
        if ($problem -and ($_.TimedOut -or $failure.Count -eq 0))
        {
            $failure.Add("Failed: $($_.Name) - $problem")
        }
        $seconds[$_.Name] = $_.Seconds

        [pscustomobject]@{
            Name = $_.Name
            ExitCode = $_.ExitCode
            Line = $_.Line
            Count = $count
            Seconds = $_.Seconds
            TimedOut = $_.TimedOut
            Problem = $problem
            Failure = [string[]]$failure
        }
    }

    if ($TimesPath)
    {
        Save-PesterDuration -Root $Root -TimesPath $TimesPath -Duration $seconds
    }
}

function Invoke-LocalCheckPester
{
    <#
    .SYNOPSIS
    Runs the Pester tests under folders, the files side by side, and returns the result of the step.
    .DESCRIPTION
    Paths and ExcludePath are relative to the root of the repository, and the tests under a folder of ExcludePath do not run.
    Without a folder there is nothing to test, and the step passes, but folders without a test file fail it.
    The log has one line for each file as it ends and the whole output of a failed one.
    The total and the names of the failed tests, ten at most, are its last lines, because a failed step shows only the end of its log.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status, Detail and FailedFile, the test files that failed, or $null when a file left no result.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string]$Log,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Paths,

        [AllowEmptyCollection()]
        [string[]]$ExcludePath = @()
    )

    if ($Paths.Count -eq 0)
    {
        return New-StepResult -Status PASS -Detail 'no test'
    }

    Install-PinnedModule -Name Pester
    # Some tests start the analyser, and two of them at once would both install it
    Install-PinnedModule -Name PSScriptAnalyzer
    $version = Get-PinnedModuleVersion -Name Pester
    $root = $Context.Root
    $excluded = @($ExcludePath | Where-Object { $_ } | ForEach-Object {
            [regex]::Escape($_.Replace('\', '/').TrimEnd('/'))
        }) -join '|'
    $found = foreach ($folder in $Paths)
    {
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $root $folder) -Filter '*.Tests.ps1' -File -Recurse)
        {
            [System.IO.Path]::GetRelativePath($root, $file.FullName).Replace('\', '/')
        }
    }
    $files = @($found | Sort-Object -Culture 'en-US' -CaseSensitive -Unique |
            Where-Object { -not $excluded -or $_ -notmatch "^($excluded)(/|\z)" })
    if ($files.Count -eq 0)
    {
        "Failed: no test file in $($Paths -join ', ')." | Add-Content -LiteralPath $Log
        return New-StepResult -Status FAIL -Detail 'no test file'
    }

    # The common Git directory, so that every worktree of the clone shares the times, in a folder of their own beside the stamps
    $gitDirectory = @('rev-parse', '--path-format=absolute', '--git-common-dir')
    $common = Invoke-Git -Path $root -ArgumentList $gitDirectory -OnFailure Null
    $times = if ($common) { Join-Path @($common)[0] 'local-check/times/pester.json' } else { '' }

    $passed = 0
    $failed = 0
    $skipped = 0
    $ended = 0
    $broken = 0
    $names = [System.Collections.Generic.List[string]]::new()
    $failedFile = [System.Collections.Generic.List[string]]::new()
    Invoke-PesterFile -Root $root -Paths $files -TimesPath $times | ForEach-Object {
        $ended++
        $counts = 'no counts'
        if ($_.Count)
        {
            $passed += $_.Count.Passed
            $failed += $_.Count.Failed
            $skipped += $_.Count.Skipped
            $counts = "$($_.Count.Passed) passed, $($_.Count.Failed) failed, $($_.Count.Skipped) skipped"
        }
        if ($_.Problem)
        {
            $broken++
            $names.AddRange($_.Failure)
            $failedFile.Add($_.Name)
            Add-Content -LiteralPath $Log -Value @(
                "FAIL $($_.Name): $($_.Problem), $counts, $($_.Seconds) s"
                "==> Output of $($_.Name)"
            )
            $_.Line | Add-Content -LiteralPath $Log
        }
        else
        {
            "PASS $($_.Name): $counts, $($_.Seconds) s" | Add-Content -LiteralPath $Log
        }
    }

    $total = "$passed tests passed, $failed failed and $skipped skipped."
    "$total $($ended - $broken) of $($files.Count) test files passed." | Add-Content -LiteralPath $Log
    $names | Select-Object -First 10 | Add-Content -LiteralPath $Log
    if ($ended -ne $files.Count)
    {
        "Failed: $ended of $($files.Count) test files left a result." | Add-Content -LiteralPath $Log
        return New-StepResult -Status FAIL -Detail "$ended of $($files.Count) test files left a result"
    }
    if ($broken -gt 0)
    {
        $detail = "$broken of $($files.Count) test files failed"
        return New-StepResult -Status FAIL -Detail $detail -FailedFile $failedFile
    }

    return New-StepResult -Status PASS -Detail "Pester $version, $passed tests passed in $($files.Count) files"
}

Export-ModuleMember -Function Get-LocalCheckDocsTestPath, Get-LocalCheckTestFolderName,
Get-LocalCheckFolderPart, Get-LocalCheckPesterPlan, Get-LocalCheckMissingFolder, Get-LocalCheckPesterCommand,
Invoke-PesterFile, Invoke-LocalCheckPester
