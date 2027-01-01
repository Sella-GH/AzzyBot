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

# What New-RepositoryCopy made in this test file, by its key
$script:RepositoryImage = [System.Collections.Generic.Dictionary[string, pscustomobject]]::new([System.StringComparer]::Ordinal)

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

function script:Get-RepositoryState
{
    <#
    .SYNOPSIS
    What exists in a repository now, one line for its folder, its Git directory and each object that the text names, or the error of reading it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Repository, [string]$Text)

    $git = if ($Repository.EndsWith('.git')) { $Repository } else { Join-Path $Repository '.git' }
    $objects = foreach ($id in [regex]::Matches($Text, '\b[0-9a-f]{40}\b'))
    {
        Join-Path $git "objects/$($id.Value.Substring(0, 2))/$($id.Value.Substring(2))"
    }
    foreach ($path in @($Repository, $git) + @($objects | Select-Object -Unique))
    {
        try
        {
            $found = if ([System.IO.File]::GetAttributes($path).HasFlag([System.IO.FileAttributes]::Directory))
            {
                "holds $([System.IO.Directory]::GetFileSystemEntries($path).ForEach({ Split-Path -Leaf $_ }) -join ', ')"
            }
            else
            {
                "is a file of $([System.IO.File]::ReadAllBytes($path).Length) bytes"
            }
            "  $path $found"
        }
        catch
        {
            $reason = $_.Exception.GetBaseException()
            "  $path - $($reason.GetType().Name): $($reason.Message)"
        }
    }
}

function script:Invoke-RepositoryGit
{
    <#
    .SYNOPSIS
    Runs git in the repository of a test and returns its output lines, or throws with the whole output and with what exists in the repository.
    .DESCRIPTION
    The state is read at once and again a second later, because a file that is gone and a file that could not be read for a moment look the same in the message of git.
    The command itself is never repeated.
    Invoke-Git of scripts/ is not used, because each test would then depend on that module.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [string[]]$ArgumentList
    )

    $PSNativeCommandUseErrorActionPreference = $false
    $output = @(git -C $Repository @ArgumentList 2>&1)
    $code = $LASTEXITCODE
    if ($code -ne 0)
    {
        $text = $output -join "`n"
        $now = Get-RepositoryState $Repository $text
        Start-Sleep -Seconds 1
        $later = Get-RepositoryState $Repository $text
        throw (@(
                "git $($ArgumentList -join ' ') in $Repository ended with exit code ${code}: $text"
                'Right after it:'
                $now
                'A second later:'
                $later
            ) -join "`n")
    }

    return [string[]]@($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
}

function script:Get-RepositoryKey
{
    <#
    .SYNOPSIS
    The key of New-RepositoryCopy for a kind of repository that holds the files.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Kind, [hashtable]$File)

    $parts = foreach ($path in $File.Keys | Sort-Object -Culture 'en-US' -CaseSensitive)
    {
        $path
        $File[$path] -join "`n"
    }

    return (@($Kind) + @($parts)) -join "`0"
}

function script:Read-RepositoryImage
{
    <#
    .SYNOPSIS
    The folders and files of a repository and of its origin, each by the end of its path behind the path of the repository.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Repository)

    $all = [System.IO.SearchOption]::AllDirectories
    $tops = @($Repository, "$Repository.git" | Where-Object { [System.IO.Directory]::Exists($_) })

    return [pscustomobject]@{
        Name = Split-Path -Leaf $Repository
        Folder = [string[]]@(foreach ($top in $tops)
            {
                $top.Substring($Repository.Length)
                foreach ($folder in [System.IO.Directory]::GetDirectories($top, '*', $all)) { $folder.Substring($Repository.Length) }
            })
        File = @(foreach ($top in $tops)
            {
                # Without the examples that Git puts into its folder of hooks, because they do nothing
                foreach ($file in [System.IO.Directory]::GetFiles($top, '*', $all) -notmatch '\.git[\\/]hooks[\\/][^\\/]+\.sample$')
                {
                    [pscustomobject]@{
                        End = $file.Substring($Repository.Length)
                        Content = [System.IO.File]::ReadAllBytes($file)
                        Mode = $IsWindows ? $null : [System.IO.File]::GetUnixFileMode($file)
                    }
                }
            })
    }
}

function script:Write-RepositoryImage
{
    <#
    .SYNOPSIS
    Writes what Read-RepositoryImage read as a repository in another folder, whose origin is the copy beside it.
    #>
    [CmdletBinding()]
    param([string]$Repository, [pscustomobject]$Image)

    foreach ($end in $Image.Folder)
    {
        $null = [System.IO.Directory]::CreateDirectory("$Repository$end")
    }
    foreach ($file in $Image.File)
    {
        [System.IO.File]::WriteAllBytes("$Repository$($file.End)", $file.Content)
        if ($null -ne $file.Mode -and $file.Mode.HasFlag([System.IO.UnixFileMode]::UserExecute))
        {
            [System.IO.File]::SetUnixFileMode("$Repository$($file.End)", $file.Mode)
        }
    }
    # The address of origin is the only place that names the folder
    $config = "$Repository/.git/config"
    $text = [System.IO.File]::ReadAllText($config)
    [System.IO.File]::WriteAllText($config, $text.Replace($Image.Name, (Split-Path -Leaf $Repository)))
}

function script:Initialize-RepositoryCopy
{
    <#
    .SYNOPSIS
    Makes a repository in a folder with the script block, or as a copy of the one that the same key gave before in this test file.
    .DESCRIPTION
    The copy starts no program, because on Windows each start of git costs more than all its files.
    The script block takes the folder, and an origin that it makes lies beside it under the same name with .git.
    Nothing else in the repository may hold the path of the folder, as a worktree and a submodule do.
    The key names everything that the script block puts into the repository.
    #>
    [CmdletBinding()]
    param([string]$Repository, [string]$Key, [scriptblock]$Build)

    $image = $null
    if ($script:RepositoryImage.TryGetValue($Key, [ref]$image))
    {
        Write-RepositoryImage $Repository $image
        return
    }
    $null = [System.IO.Directory]::CreateDirectory($Repository)
    $null = & $Build $Repository
    $script:RepositoryImage[$Key] = Read-RepositoryImage $Repository
}

function script:Get-NewRepositoryPath
{
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Name)

    return Join-Path $TestDrive "$Name-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
}

function script:New-RepositoryCopy
{
    <#
    .SYNOPSIS
    The folder of a new repository, which Initialize-RepositoryCopy makes.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Name, [string]$Key, [scriptblock]$Build)

    $path = Get-NewRepositoryPath $Name
    Initialize-RepositoryCopy $path $Key $Build

    return $path
}

function script:Initialize-Repository
{
    <#
    .SYNOPSIS
    Makes a repository in a folder whose first commit holds the files, on the branch main.
    #>
    [CmdletBinding()]
    param([string]$Repository, [hashtable]$File)

    Initialize-RepositoryCopy $Repository (Get-RepositoryKey 'files' $File) {
        param([string]$folder)
        Initialize-RepositoryCopy $folder 'empty' {
            param([string]$empty)
            Invoke-RepositoryGit $empty 'init', '--quiet', '--initial-branch=main'
            [System.IO.File]::AppendAllLines((Join-Path $empty '.git/config'), $script:RepositorySetting)
        }
        Set-RepositoryFile $folder 'keep.txt' 'one'
        foreach ($key in $File.Keys)
        {
            Set-RepositoryFile $folder $key $File[$key]
        }
        Invoke-RepositoryGit $folder 'add', '--all'
        Invoke-RepositoryGit $folder 'commit', '--quiet', '--message', 'one'
    }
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

    $path = Get-NewRepositoryPath $Name
    Initialize-Repository $path $File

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

    $path = Get-NewRepositoryPath $Name
    Initialize-RepositoryWithOrigin $path $File

    return $path
}

function script:Initialize-RepositoryWithOrigin
{
    <#
    .SYNOPSIS
    Makes the repository of New-RepositoryWithOrigin in a folder, with its origin beside it.
    #>
    [CmdletBinding()]
    param([string]$Repository, [hashtable]$File)

    Initialize-RepositoryCopy $Repository (Get-RepositoryKey 'origin' $File) {
        param([string]$folder)
        Initialize-Repository $folder $File
        Invoke-RepositoryGit $folder 'init', '--quiet', '--bare', "$folder.git"
        Invoke-RepositoryGit $folder 'remote', 'add', 'origin', "$folder.git"
        Invoke-RepositoryGit $folder 'push', '--quiet', 'origin', 'main'
    }
}

function script:Add-RepositoryCommit
{
    <#
    .SYNOPSIS
    Commits the files, each with its text changed.
    #>
    [CmdletBinding()]
    param([string]$Repository, [string[]]$ChangedPath, [string]$Message = 'change')

    foreach ($path in $ChangedPath)
    {
        Set-RepositoryFile $Repository $path 'changed'
    }
    Invoke-RepositoryGit $Repository 'add', '--all'
    Invoke-RepositoryGit $Repository 'commit', '--quiet', '--allow-empty', '--message', $Message
}

function script:Add-IgnoredSubmodule
{
    <#
    .SYNOPSIS
    Adds a committed submodule in sub whose changes .gitmodules tells git to ignore.
    #>
    [CmdletBinding()]
    param([string]$Repository)

    $inner = New-Repository 'inner' @{ 'inner.txt' = 'one' }
    Invoke-RepositoryGit $Repository '-c', 'protocol.file.allow=always', 'submodule', '--quiet', 'add', $inner, 'sub'
    Invoke-RepositoryGit $Repository 'config', '--file', '.gitmodules', 'submodule.sub.ignore', 'all'
    Invoke-RepositoryGit $Repository 'add', '--all'
    Invoke-RepositoryGit $Repository 'commit', '--quiet', '--message', 'submodule'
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
