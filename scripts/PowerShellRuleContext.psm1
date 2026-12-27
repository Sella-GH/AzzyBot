# What a rule of our own sees of one PowerShell file, and the questions that several rules ask about it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Test-PowerShellRuleTestFile
{
    <#
    .SYNOPSIS
    True for a file of the tests: one whose name ends in .Tests.ps1, or one below a folder named tests.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Path
    )

    if ($Path -match '\.Tests\.ps1\z')
    {
        return $true
    }

    # Only the folders inside the repository count, because a checkout can itself lie below a folder named tests
    # The methods of Path, because Split-Path and Join-Path fail on a drive that does not exist
    $folder = [string][System.IO.Path]::GetDirectoryName($Path)
    $root = $folder
    while ($root -and -not (Test-Path -LiteralPath ([System.IO.Path]::Combine($root, '.git'))))
    {
        $root = [string][System.IO.Path]::GetDirectoryName($root)
    }
    if ($root)
    {
        $folder = $folder.Substring($root.Length)
    }

    return ($folder -split '[\\/]') -contains 'tests'
}

function Get-PowerShellRuleKind
{
    <#
    .SYNOPSIS
    The kind of a file from its path: Module, Test, Script for a started script, or Other.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Path
    )

    if ($Path -match '\.psm1\z')
    {
        return 'Module'
    }
    if ($Path -match '\.Tests\.ps1\z')
    {
        return 'Test'
    }
    if ($Path -notmatch '\.ps1\z')
    {
        return 'Other'
    }
    if (Test-PowerShellRuleTestFile -Path $Path)
    {
        # Such a file is loaded with a dot-source by the tests beside it
        return 'Other'
    }

    return 'Script'
}

function Get-PowerShellRuleContext
{
    <#
    .SYNOPSIS
    The context of a file, which every rule reads.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, Kind, Text, Ast, Token and Node, which holds the nodes of the tree by the name of their type.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.ScriptBlockAst]$ScriptBlockAst
    )

    $path = [string]$ScriptBlockAst.Extent.File
    $text = $ScriptBlockAst.Extent.StartScriptPosition.GetFullScript()
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseInput($text, $path, [ref]$tokens, [ref]$errors)

    $nodes = @{}
    foreach ($node in $ScriptBlockAst.FindAll({ $true }, $true))
    {
        $type = $node.GetType().Name
        if (-not $nodes.ContainsKey($type))
        {
            $nodes[$type] = [System.Collections.Generic.List[System.Management.Automation.Language.Ast]]::new()
        }
        $nodes[$type].Add($node)
    }

    return [pscustomobject]@{
        Path = $path
        Kind = Get-PowerShellRuleKind -Path $path
        Text = $text
        Ast = $ScriptBlockAst
        Token = $tokens
        Node = $nodes
    }
}

function Get-PowerShellRuleNode
{
    <#
    .SYNOPSIS
    The nodes of a file whose type has one of the names.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.Ast])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [string[]]$Type
    )

    foreach ($name in $Type)
    {
        if ($Context.Node.ContainsKey($name))
        {
            $Context.Node[$name]
        }
    }
}

function New-PowerShellRuleFinding
{
    <#
    .SYNOPSIS
    A finding of a rule.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.IScriptExtent]$Extent,

        [Parameter(Mandatory)]
        [string]$Message
    )

    return [pscustomobject]@{ Extent = $Extent; Message = $Message }
}

function Get-PowerShellRuleExtent
{
    <#
    .SYNOPSIS
    The extent of the one character at an offset of the text.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.IScriptExtent])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [int]$Offset
    )

    # Only the parser makes an extent with offsets, which a suppression compares. So it reads a text that is blank except for one letter at the place
    $blank = [regex]::Replace($Context.Text.Substring(0, $Offset), '[^\r\n]', ' ')
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseInput(
        "${blank}x", $Context.Path, [ref]$tokens, [ref]$errors)

    return @($tokens | Where-Object { $_.Text -eq 'x' })[0].Extent
}

function Get-PowerShellRuleCommandName
{
    <#
    .SYNOPSIS
    The name of a command without the module of PowerShell in front of it, or an empty text when only the run can tell it.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.CommandAst]$Command
    )

    return "$($Command.GetCommandName())" -replace '^Microsoft\.PowerShell\.\w+\\', ''
}

function Get-PowerShellRuleParameter
{
    <#
    .SYNOPSIS
    The parameters of a command that stand for a name, which may be shortened.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.CommandParameterAst])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.CommandAst]$Command,

        [Parameter(Mandatory)]
        [string]$Name,

        # The shortest beginning of the name that no other parameter of the command shares
        [Parameter(Mandatory)]
        [int]$MinimumLength
    )

    foreach ($element in $Command.CommandElements)
    {
        if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and
            $element.ParameterName.Length -ge $MinimumLength -and
            $Name -match "^$([regex]::Escape($element.ParameterName))")
        {
            $element
        }
    }
}

function Get-PowerShellRuleFunction
{
    <#
    .SYNOPSIS
    The functions that a node stands in, the innermost first.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.FunctionDefinitionAst])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]$Node
    )

    for ($parent = $Node.Parent; $null -ne $parent; $parent = $parent.Parent)
    {
        if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst])
        {
            $parent
        }
    }
}

function Get-PowerShellRuleDeclaredParameter
{
    <#
    .SYNOPSIS
    The parameters that a function declares, behind its name or in its param block.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.ParameterAst])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.FunctionDefinitionAst]$FunctionDefinition
    )

    if ($null -ne $FunctionDefinition.Parameters)
    {
        return $FunctionDefinition.Parameters
    }
    if ($null -ne $FunctionDefinition.Body.ParamBlock)
    {
        return $FunctionDefinition.Body.ParamBlock.Parameters
    }
}

function Get-PowerShellRuleAttribute
{
    <#
    .SYNOPSIS
    The attributes of a param block with a name, which is written short or in full.
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.AttributeAst])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [System.Management.Automation.Language.ParamBlockAst]$ParamBlock,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if ($null -eq $ParamBlock)
    {
        return
    }
    foreach ($attribute in $ParamBlock.Attributes)
    {
        if ($attribute -is [System.Management.Automation.Language.AttributeAst] -and $attribute.TypeName.FullName -match "(^|\.)$Name(Attribute)?\z")
        {
            $attribute
        }
    }
}

Export-ModuleMember -Function Get-PowerShellRuleDeclaredParameter, Get-PowerShellRuleAttribute, Get-PowerShellRuleKind,
Test-PowerShellRuleTestFile, Get-PowerShellRuleContext, Get-PowerShellRuleNode, New-PowerShellRuleFinding,
Get-PowerShellRuleExtent, Get-PowerShellRuleCommandName, Get-PowerShellRuleParameter, Get-PowerShellRuleFunction
