# The rules of our own for the head of a script: strict mode, the version and the help.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

$script:RequiredVersion = [version]'7.6'

function Test-StrictTest
{
    # Whether a test file loads TestHelpers.ps1 in a BeforeAll. At the top of the file it reaches no test, because Pester runs them later in another scope
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        if ($command.InvocationOperator -ne 'Dot' -or "$($command.CommandElements[0])" -notmatch '[\\/''"]TestHelpers\.ps1\b')
        {
            continue
        }
        for ($node = $command.Parent; $null -ne $node; $node = $node.Parent)
        {
            if ($node -is [System.Management.Automation.Language.CommandAst] -and
                (Get-PowerShellRuleCommandName -Command $node) -eq 'BeforeAll')
            {
                return $true
            }
        }
    }

    return $false
}

function Find-UseStrictModeFinding
{
    <#
    .SYNOPSIS
    The modules, started scripts and tests that do not run with strict mode and Stop.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    if ($Context.Kind -eq 'Test')
    {
        if (-not (Test-StrictTest -Context $Context))
        {
            $message = 'Load TestHelpers.ps1 with a dot-source in BeforeAll, which sets strict mode and Stop for the tests.'
            New-PowerShellRuleFinding -Extent $Context.Ast.Extent -Message $message
        }
        return
    }
    # The tests get both from this file, so it needs them although it is only loaded
    if ($Context.Kind -notin 'Module', 'Script' -and
        [System.IO.Path]::GetFileName($Context.Path) -ne 'TestHelpers.ps1')
    {
        return
    }

    $strict = $false
    $stop = $false
    foreach ($block in $Context.Ast.BeginBlock, $Context.Ast.ProcessBlock, $Context.Ast.EndBlock)
    {
        if ($null -eq $block)
        {
            continue
        }
        foreach ($statement in $block.Statements)
        {
            if ($statement -is [System.Management.Automation.Language.PipelineAst] -and
                $statement.PipelineElements[0] -is [System.Management.Automation.Language.CommandAst] -and
                (Get-PowerShellRuleCommandName -Command $statement.PipelineElements[0]) -eq 'Set-StrictMode')
            {
                $strict = $strict -or "$($statement.PipelineElements[0])" -match '-Version[\s:]+[''"]?Latest'
            }
            elseif ($statement -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                "$($statement.Left)" -eq '$ErrorActionPreference')
            {
                $stop = $stop -or "$($statement.Right)" -match '^([''"]Stop[''"]|\[[\w.]*ActionPreference\]::Stop)\z'
            }
        }
    }
    if (-not ($strict -and $stop))
    {
        New-PowerShellRuleFinding -Extent $Context.Ast.Extent -Message "Write Set-StrictMode -Version Latest and `$ErrorActionPreference = 'Stop' at the top level of the file."
    }
}

function Find-UseRequiredVersionFinding
{
    <#
    .SYNOPSIS
    The started scripts that do not require the version of PowerShell.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    if ($Context.Kind -ne 'Script')
    {
        return
    }

    $requirements = $Context.Ast.ScriptRequirements
    if ($null -eq $requirements -or $null -eq $requirements.RequiredPSVersion -or
        $requirements.RequiredPSVersion -lt $script:RequiredVersion)
    {
        New-PowerShellRuleFinding -Extent $Context.Ast.Extent -Message "Start the script with #Requires -Version $($script:RequiredVersion) or newer, so that an older PowerShell stops with a clear message."
    }
}

function Find-UseScriptHelpFinding
{
    <#
    .SYNOPSIS
    The started scripts without a synopsis, and their parameters without a description.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    if ($Context.Kind -ne 'Script')
    {
        return
    }

    $help = $Context.Ast.GetHelpContent()
    if ($null -eq $help -or [string]::IsNullOrWhiteSpace($help.Synopsis))
    {
        $message = 'Give the script a comment-based help with a .SYNOPSIS and a .PARAMETER for each parameter.'
        if ($null -eq $help -and $Context.Text -match '(?im)^#Requires[^\r\n]*\r?\n<#')
        {
            $message = 'Put a blank line between #Requires and the help, because PowerShell does not find the help without it.'
        }
        New-PowerShellRuleFinding -Extent $Context.Ast.Extent -Message $message
        return
    }

    $block = $Context.Ast.ParamBlock
    if ($null -eq $block)
    {
        return
    }
    $previous = $block.Extent.StartOffset
    foreach ($parameter in $block.Parameters)
    {
        $name = $parameter.Name.VariablePath.UserPath
        $key = $name.ToUpperInvariant()
        # Get-Help also takes a comment in front of the parameter as its description
        $commented = @($Context.Token | Where-Object {
                $_.Kind -eq 'Comment' -and $_.Extent.StartOffset -ge $previous -and
                $_.Extent.EndOffset -le $parameter.Name.Extent.StartOffset
            }).Count -gt 0
        $previous = $parameter.Extent.EndOffset
        if (-not $commented -and
            -not ($help.Parameters.ContainsKey($key) -and -not [string]::IsNullOrWhiteSpace($help.Parameters[$key])))
        {
            New-PowerShellRuleFinding -Extent $parameter.Extent -Message "Describe the parameter -$name with .PARAMETER $name in the help of the script."
        }
    }
}

Export-ModuleMember -Function Find-UseStrictModeFinding, Find-UseRequiredVersionFinding, Find-UseScriptHelpFinding
