# One type for each parameter name of a repository: what one file declares, and the comparison over all files, which no rule of the analyser can make.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

$script:Rule = 'UseOneParameterType'

# Whether a function or the script around a parameter suppresses the rule for it, as the analyser reads the attribute for its own rules
function Test-Suppressed
{
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.ParameterAst]$Parameter
    )

    for ($node = $Parameter.Parent; $null -ne $node; $node = $node.Parent)
    {
        if ($node -isnot [System.Management.Automation.Language.ScriptBlockAst])
        {
            continue
        }
        foreach ($attribute in Get-PowerShellRuleAttribute -ParamBlock $node.ParamBlock -Name SuppressMessage)
        {
            $values = @($attribute.PositionalArguments)
            # An empty name stands for every name, as for the other rules
            if ($values.Count -ge 2 -and $values[0].SafeGetValue() -eq $script:Rule -and
                $values[1].SafeGetValue() -in '', $Parameter.Name.VariablePath.UserPath)
            {
                return $true
            }
        }
    }

    return $false
}

function Get-PowerShellParameterDeclaration
{
    <#
    .SYNOPSIS
    The parameters of a file that take part in the comparison.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name, Type as it resolves, Written as the file writes it, File and Line.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.ScriptBlockAst]$ScriptBlockAst,

        # The path of the file inside its repository
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (@($Path -split '[\\/]' | Select-Object -SkipLast 1) -contains 'tests')
    {
        return
    }

    $declared = @(
        foreach ($definition in $ScriptBlockAst.FindAll(
                { param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
        {
            Get-PowerShellRuleDeclaredParameter -FunctionDefinition $definition
        }
        if ($Path -match '\.ps1\z' -and $null -ne $ScriptBlockAst.ParamBlock)
        {
            $ScriptBlockAst.ParamBlock.Parameters
        }
    )
    foreach ($parameter in $declared)
    {
        # UseParameterType reports a parameter without a type
        $constraint = $parameter.Attributes |
            Where-Object { $_ -is [System.Management.Automation.Language.TypeConstraintAst] } | Select-Object -Last 1
        if ($null -eq $constraint -or (Test-Suppressed -Parameter $parameter))
        {
            continue
        }
        $type = $constraint.TypeName.GetReflectionType()
        [pscustomobject]@{
            Name = $parameter.Name.VariablePath.UserPath
            # A type that is not loaded here is compared by what the file writes
            Type = if ($null -ne $type) { $type.ToString() } else { $constraint.TypeName.FullName }
            Written = "[$($constraint.TypeName.FullName)]"
            File = $Path
            Line = $parameter.Name.Extent.StartLineNumber
        }
    }
}

function Find-UseOneParameterTypeFinding
{
    <#
    .SYNOPSIS
    The places whose parameter has another type than most of its name.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with File, Line and Message.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        # What Get-PowerShellParameterDeclaration returned for all files
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$Declaration
    )

    $findings = foreach ($name in $Declaration | Group-Object -Property Name)
    {
        $types = @($name.Group | Group-Object -Property Type |
                Sort-Object -Property @{ Expression = 'Count'; Descending = $true }, Name)
        if ($types.Count -lt 2)
        {
            continue
        }
        # With two types that are equally common none is the usual one, and every place is reported
        $common = if ($types[0].Count -gt $types[1].Count) { $types[0].Name } else { '' }
        $examples = foreach ($type in $types)
        {
            $first = @($type.Group | Sort-Object -Property File, Line)[0]
            "$($first.Written) in $($first.File):$($first.Line)"
        }
        foreach ($place in $name.Group | Where-Object { $_.Type -ne $common })
        {
            [pscustomobject]@{
                File = $place.File
                Line = $place.Line
                Message = "-$($place.Name) has more than one type: $($examples -join ', '). Give the name one type, or another name where it means something else."
            }
        }
    }

    return $findings | Sort-Object -Property File, Line, Message
}

Export-ModuleMember -Function Get-PowerShellParameterDeclaration, Find-UseOneParameterTypeFinding
