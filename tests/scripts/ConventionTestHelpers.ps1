# The set-up that the conventions tests share. Dot-source it after TestHelpers.ps1 in the BeforeAll of a test file.
# Pester runs only *.Tests.ps1, so this file is not a test.

$script:ConventionScript = Join-Path $script:Scripts 'Test-Conventions.ps1'

function script:Get-Rule
{
    <#
    .SYNOPSIS
    The findings of a whole check of a repository, as path:line:rule.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Repository, [hashtable]$Option = @{ All = $true })

    return Get-Finding $Repository $Option | ForEach-Object { "$($_.Path):$($_.Line):$($_.Rule)" }
}

# The characters that the rules look for and the waiver are built here, so that this file holds none of them
$script:Dash = [string][char]0x2014
$script:Allow = 'conventions-check:' + ' allow'

function script:Set-CheckConfigurationFile
{
    <#
    .SYNOPSIS
    Writes scripts/checks.json of a repository.
    #>
    [CmdletBinding()]
    param([string]$Repository, [hashtable]$Configuration)

    Set-RepositoryFile $Repository 'scripts/checks.json' (ConvertTo-Json -InputObject $Configuration -Depth 5 -Compress)
}

function script:New-RuleRepository
{
    <#
    .SYNOPSIS
    A repository like New-Repository with one of the optional rules switched on.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Rule, [string]$Name, [hashtable]$File = @{})

    $repository = New-Repository $Name $File
    Set-CheckConfigurationFile $repository @{ conventions = @{ rules = @($Rule) } }

    return $repository
}

function script:Get-Finding
{
    <#
    .SYNOPSIS
    The findings of a whole check of a repository.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string]$Repository, [hashtable]$Option = @{ All = $true })

    return (Invoke-ConventionCheck -Path $Repository -Base main @Option).Findings
}
