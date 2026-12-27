# The set-up that the Pester tests of the scripts share. Dot-source it in the BeforeAll of a test file:
#   . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
# $script:Root is the root of this repository, and the files of a test go to $TestDrive.
# Pester runs only *.Tests.ps1, so this file is not a test.

# They reach the tests of the file that loads this one, where a misspelled variable is otherwise empty and its check can pass
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:Root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$script:Scripts = Join-Path $script:Root 'scripts'

# Written at once, because the suite makes hundreds of repositories and each git config starts a program.
# Without maintenance.auto each commit starts one more, which looks for work that such a small repository never has.
$script:RepositorySetting = [string[]]@(
    '[user]', 'name = test', 'email = test@example.test'
    '[commit]', 'gpgsign = false'
    '[core]', 'autocrlf = false', 'quotepath = true'
    '[status]', 'renames = true'
    '[maintenance]', 'auto = false'
)

function script:Import-ScriptModule
{
    <#
    .SYNOPSIS
    Imports modules of scripts/ by name, again when they are loaded.
    #>
    [CmdletBinding()]
    param([string[]]$ModuleName)

    foreach ($module in $ModuleName)
    {
        # test-graph: allow-data - The graph reads the names of the modules at each call.
        Import-Module (Join-Path $script:Scripts "$module.psm1") -Force
    }
}

function script:Set-RepositoryFile
{
    <#
    .SYNOPSIS
    Writes the lines as a file of a repository, with the folders that it needs.
    #>
    [CmdletBinding()]
    param([string]$Repository, [string]$Path, [string[]]$Line)

    $full = Join-Path $Repository $Path
    $null = New-Item -ItemType Directory -Path (Split-Path -Parent $full) -Force
    [System.IO.File]::WriteAllText($full, (($Line -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
}

function script:New-Repository
{
    <#
    .SYNOPSIS
    A repository whose first commit holds the files, on the branch main.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Name, [hashtable]$File = @{})

    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $true
    $path = Join-Path $TestDrive "$Name-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
    $null = New-Item -ItemType Directory -Path $path
    git -C $path init --quiet --initial-branch=main
    [System.IO.File]::AppendAllLines((Join-Path $path '.git/config'), $script:RepositorySetting)
    Set-RepositoryFile $path 'keep.txt' 'one'
    foreach ($key in $File.Keys)
    {
        Set-RepositoryFile $path $key $File[$key]
    }
    git -C $path add --all
    git -C $path commit --quiet --message one

    return $path
}

function script:New-RepositoryWithOrigin
{
    <#
    .SYNOPSIS
    A repository like New-Repository with a bare origin that already holds main.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Name, [hashtable]$File = @{})

    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $true
    $repository = New-Repository $Name $File
    $origin = Join-Path $TestDrive "origin-$([guid]::NewGuid().ToString('N').Substring(0, 8)).git"
    git init --quiet --bare $origin
    git -C $repository remote add origin $origin
    git -C $repository push --quiet origin main 2> $null

    return $repository
}

function script:Add-RepositoryCommit
{
    <#
    .SYNOPSIS
    Commits the files, each with its text changed.
    #>
    [CmdletBinding()]
    param([string]$Repository, [string[]]$ChangedPath, [string]$Message = 'change')

    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $true
    foreach ($path in $ChangedPath)
    {
        Set-RepositoryFile $Repository $path 'changed'
    }
    git -C $Repository add --all
    git -C $Repository commit --quiet --allow-empty --message $Message
}

function script:Add-IgnoredSubmodule
{
    <#
    .SYNOPSIS
    Adds a committed submodule in sub whose changes .gitmodules tells git to ignore.
    #>
    [CmdletBinding()]
    param([string]$Repository)

    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $true
    $inner = New-Repository 'inner' @{ 'inner.txt' = 'one' }
    git -C $Repository -c protocol.file.allow=always submodule --quiet add $inner sub 2> $null
    git -C $Repository config --file .gitmodules submodule.sub.ignore all
    git -C $Repository add --all
    git -C $Repository commit --quiet --message submodule
}

function script:Invoke-ChildScript
{
    <#
    .SYNOPSIS
    Runs a script in a child process and returns its exit code and its output lines.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Script, [string[]]$Argument = @(), [string]$WorkingDirectory = $TestDrive)

    Push-Location $WorkingDirectory
    try
    {
        $output = & ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -File $Script @Argument 2>&1
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Line = @($output | ForEach-Object { "$_" }) }
    }
    finally
    {
        Pop-Location
    }
}
