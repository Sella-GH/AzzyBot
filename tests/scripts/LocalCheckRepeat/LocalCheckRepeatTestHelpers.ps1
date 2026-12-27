# The set-up that the test files of LocalCheckRepeat.psm1 share, on top of TestHelpers.ps1 and LocalCheckTestHelpers.ps1. Dot-source it after them in the BeforeAll of a test file:
#   . (Join-Path $PSScriptRoot 'LocalCheckRepeatTestHelpers.ps1')

Import-ScriptModule 'LocalCheckDefinition', 'LocalCheckParts', 'LocalCheckRepeat', 'LocalCheckResult', 'LocalCheckRun', 'LocalCheckStamp'

$script:Definition = New-TestDefinition @{
    Path = @(
        @{ Pattern = 'src/*'; Part = 'build' }
        @{ Pattern = 'src/Package.props', 'pack/*'; Part = 'package' }
        @{ Pattern = 'keep.txt' }
        @{ Pattern = 'docs/asks/*'; Test = 'tests/scripts/Lib' }
    )
}
# Scripts with a test folder each, one of them for the part docs, and an entry point that uses a module
$script:ToolFile = @{
    'scripts/Core.psm1' = 'function Get-Core { }'
    'scripts/Lib.psm1' = 'function Get-Lib { }'
    'scripts/Other.psm1' = 'function Get-Other { }'
    'scripts/PathGlob.psm1' = 'function Get-Glob { }'
    'scripts/Invoke-LocalCheck.ps1' = 'Import-Module (Join-Path $PSScriptRoot ''Core.psm1'')'
    'tests/scripts/Lib/Lib.Tests.ps1' = 'Import-Module (Join-Path $script:Scripts ''Lib.psm1'')'
    'tests/scripts/Other/Other.Tests.ps1' = 'Import-Module (Join-Path $script:Scripts ''Other.psm1'')'
    'tests/scripts/PathGlob/PathGlob.Tests.ps1' = 'Import-Module (Join-Path $script:Scripts ''PathGlob.psm1'')'
}
$script:Lib = 'tests/scripts/Lib'
$script:Other = 'tests/scripts/Other'

# A feature branch off main that changes the paths, with origin holding main
function script:New-FeatureRepository
{
    [CmdletBinding()]
    [OutputType([string])]
    param([string[]]$ChangedPath)

    $repository = New-RepositoryWithOrigin 'repeat' $script:ToolFile
    git -C $repository checkout --quiet -b feature
    Add-RepositoryCommit $repository $ChangedPath

    return $repository
}

# Every correction writes another text, so that each one is a change
function script:Add-Correction
{
    [CmdletBinding()]
    param([string]$Repository, [string[]]$ChangedPath, [switch]$Amend)

    foreach ($path in $ChangedPath)
    {
        Set-RepositoryFile $Repository $path "fixed-$([guid]::NewGuid().ToString('N'))"
    }
    git -C $Repository add --all
    git -C $Repository commit --quiet --message fix $(if ($Amend) { '--amend' })
}

# Moves main and origin/main on by what the block commits, and takes main over into the branch feature
function script:Update-FromMain
{
    [CmdletBinding()]
    param([string]$Repository, [scriptblock]$Change, [switch]$Rebase)

    git -C $Repository checkout --quiet main
    & $Change
    git -C $Repository push --quiet origin main 2> $null
    git -C $Repository checkout --quiet feature
    if ($Rebase)
    {
        git -C $Repository rebase --quiet main
    }
    else
    {
        git -C $Repository merge --quiet --no-edit main
    }
}

# A run whose steps pass, except the failed and the skipped ones, and returns what the repeat chose
function script:Invoke-FakeRun
{
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$Repository,
        # The failed steps, each with its failed test files or $null
        [hashtable]$Failed = @{},
        [string[]]$SkippedStep = @(),
        [string[]]$RequestedName = 'auto',
        [string]$Base = 'main',
        [hashtable]$Option = @{},
        [scriptblock]$During = { }
    )

    $state = Get-LocalCheckState -Root $Repository
    $common = @{ Definition = $script:Definition; Root = $Repository; Base = $Base }
    $request = Resolve-LocalCheckRequest @common -Head $state.Head -Part $RequestedName
    $repeat = Get-LocalCheckRepeat @common -Request $request -StateBefore $state @Option
    $context = New-TestContext $script:Definition $Repository $request.Part $request.Pester $Base -Repeat $repeat
    $rows = @(foreach ($step in $context.Step)
        {
            $status = if ($Failed.ContainsKey($step.Name)) { 'FAIL' }
            elseif ($step.Name -in $SkippedStep) { 'SKIP' }
            else { 'PASS' }
            [pscustomobject]@{
                Step = $step.Name
                Status = $status
                Seconds = 1
                Detail = 'done'
                MaySkip = $status -eq 'SKIP' ? 'it needs a device' : ''
                FailedFile = $Failed[$step.Name]
            }
        })
    Clear-LocalCheckRepeat -Context $context -StateBefore $state -Repeat $repeat
    & $During
    Save-LocalCheckRepeat -Context $context -StateBefore $state -Repeat $repeat -Row $rows

    return $repeat
}

function script:Get-Head
{
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Repository)

    return git -C $Repository rev-parse HEAD
}

function script:Get-KeptPart
{
    [CmdletBinding()]
    [OutputType([string[]])]
    param([pscustomobject]$Repeat)

    return [string[]]@(foreach ($entry in $Repeat.Kept) { if (-not $entry.Folder) { $entry.Part } })
}

# What each test starts from: no variable CI, a fixed answer for the versions and a change of several parts
function script:Initialize-RepeatTest
{
    [CmdletBinding()]
    param()

    $script:SavedCI = $env:CI
    $env:CI = $null
    $script:Version = @('PowerShell 1')
    $script:Changed = @('src/Package.props', '.github/workflows/ci.yml', 'scripts/Lib.psm1', 'scripts/Other.psm1')
    $script:Everything = @('workflows', 'powershell', 'pester', 'linux', 'build', 'package')
}
