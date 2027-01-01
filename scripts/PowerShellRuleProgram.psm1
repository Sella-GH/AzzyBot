# The rules of our own for starting programs and ending with an exit code.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

# The functions of PowerShell without a hyphen, which are no programs
$script:BuiltInFunctions = 'cd..', 'cd\', 'cd~', 'help', 'mkdir', 'more', 'oss', 'pause', 'prompt', 'TabExpansion2'

function Test-EngineCall
{
    # Whether a command starts the running PowerShell again, with & ([System.Environment]::ProcessPath)
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.CommandAst]$Command
    )

    return $Command.InvocationOperator -eq 'Ampersand' -and "$($Command.CommandElements[0])" -match '^\(\s*\[(System\.)?Environment\]::ProcessPath\s*\)\z'
}

function Get-ShellSwitch
{
    # The switch of pwsh that an argument stands for, which may be shortened, or an empty text
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ShellArgument
    )

    if ($ShellArgument -notmatch '^-(?<name>[a-z]+)\z')
    {
        return ''
    }
    $name = $Matches.name
    foreach ($known in @(
            @{ Name = 'NoProfile'; Length = 3 }
            @{ Name = 'NonInteractive'; Length = 4 }
            @{ Name = 'File'; Length = 1 }
            @{ Name = 'Command'; Length = 1 }
            @{ Name = 'CommandWithArgs'; Length = 8 }
            @{ Name = 'EncodedCommand'; Length = 1 }
            @{ Name = 'Interactive'; Length = 1 }
            @{ Name = 'Login'; Length = 1 }
            @{ Name = 'NoExit'; Length = 3 }
            @{ Name = 'NoLogo'; Length = 3 }
        ))
    {
        if ($name.Length -ge $known.Length -and $known.Name -match "^$([regex]::Escape($name))")
        {
            return $known.Name
        }
    }
    if ($name -eq 'cwa')
    {
        return 'CommandWithArgs'
    }
    if ($name -eq 'ec')
    {
        return 'EncodedCommand'
    }

    return ''
}

function Test-UnattendedStart
{
    # Whether a start of pwsh runs no script or text, has both switches in front of it, or takes arguments that the file does not show
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.CommandAst]$Command
    )

    $found = @{}
    # Whether the next argument can be a script: it follows the program or a switch, and not a parameter that takes it as its value
    $isScriptPlace = $true
    $elements = $Command.CommandElements
    for ($index = 1; $index -lt $elements.Count; $index++)
    {
        $element = $elements[$index]
        $argument = ''
        if ($element -is [System.Management.Automation.Language.CommandParameterAst])
        {
            $argument = "-$($element.ParameterName)"
        }
        elseif ($element -is [System.Management.Automation.Language.StringConstantExpressionAst])
        {
            $argument = $element.Value
        }
        elseif ($element -is [System.Management.Automation.Language.VariableExpressionAst])
        {
            # A variable after a parameter such as -WorkingDirectory is its value, and any other one can hold the switches
            $before = $elements[$index - 1]
            if ($element.Splatted -or $before -isnot [System.Management.Automation.Language.CommandParameterAst] -or
                (Get-ShellSwitch -ShellArgument "-$($before.ParameterName)") -in 'NoProfile', 'NonInteractive')
            {
                return $true
            }
        }
        elseif ($element -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -and
            $element.Value -match '\.ps1\z')
        {
            $argument = $element.Value
        }
        $shellSwitch = Get-ShellSwitch -ShellArgument $argument
        $isScript = $isScriptPlace -and $argument -and $argument -cnotmatch '^-'
        if ($isScript -or $shellSwitch -in 'File', 'Command', 'CommandWithArgs', 'EncodedCommand')
        {
            return $found.ContainsKey('NoProfile') -and $found.ContainsKey('NonInteractive')
        }
        $isScriptPlace = [bool]$shellSwitch
        if ($shellSwitch)
        {
            $found[$shellSwitch] = $true
        }
    }

    return $true
}

function Find-UseNonInteractiveFinding
{
    <#
    .SYNOPSIS
    The starts of pwsh that can ask a question or load a profile.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $message = 'Start pwsh with both -NoProfile and -NonInteractive, because it otherwise can wait for an answer or run the profile of the person.'
    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        $leaf = @((Get-PowerShellRuleCommandName -Command $command) -split '[\\/]')[-1]
        if (($leaf -in 'pwsh', 'pwsh.exe' -or (Test-EngineCall -Command $command)) -and
            -not (Test-UnattendedStart -Command $command))
        {
            New-PowerShellRuleFinding -Extent $command.Extent -Message $message
        }
    }

    # A list of arguments: the elements of @(...), or of a comma list that is not the content of one
    $lists = [System.Collections.Generic.List[object]]::new()
    foreach ($list in Get-PowerShellRuleNode -Context $Context -Type ArrayExpressionAst)
    {
        $elements = foreach ($statement in $list.SubExpression.Statements)
        {
            if ($statement -is [System.Management.Automation.Language.PipelineAst] -and
                $statement.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst])
            {
                $expression = $statement.PipelineElements[0].Expression
                if ($expression -is [System.Management.Automation.Language.ArrayLiteralAst]) { $expression.Elements }
                else { $expression }
            }
        }
        $lists.Add([pscustomobject]@{ Extent = $list.Extent; Element = @($elements) })
    }
    foreach ($list in Get-PowerShellRuleNode -Context $Context -Type ArrayLiteralAst)
    {
        # Above the comma list stand its expression, its pipeline and the block of the statements of @(...)
        if ($list.Parent.Parent.Parent.Parent -isnot [System.Management.Automation.Language.ArrayExpressionAst])
        {
            $lists.Add([pscustomobject]@{ Extent = $list.Extent; Element = @($list.Elements) })
        }
    }
    foreach ($list in $lists)
    {
        $switches = @(
            foreach ($element in $list.Element)
            {
                if ($element -is [System.Management.Automation.Language.StringConstantExpressionAst])
                {
                    Get-ShellSwitch -ShellArgument $element.Value
                }
            }
        )
        if ($switches -contains 'NoProfile' -and $switches -notcontains 'NonInteractive')
        {
            New-PowerShellRuleFinding -Extent $list.Extent -Message $message
        }
    }
}

function Test-PreferenceSet
{
    # Whether one of the statements sets $PSNativeCommandUseErrorActionPreference to the state
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Management.Automation.Language.Ast[]]$Statement,

        [Parameter(Mandatory)]
        [bool]$State
    )

    foreach ($assignment in $Statement)
    {
        if ($assignment -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $assignment.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
            $assignment.Left.VariablePath.UserPath -eq 'PSNativeCommandUseErrorActionPreference' -and
            "$($assignment.Right)" -eq "`$$State")
        {
            return $true
        }
    }

    return $false
}

function Find-UseNativeErrorActionFinding
{
    <#
    .SYNOPSIS
    The calls of programs in a file that does not stop on their failure, and the functions that read an exit code without switching the stop off.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    if ($Context.Kind -notin 'Module', 'Script')
    {
        return
    }

    $top = @($Context.Ast.BeginBlock, $Context.Ast.ProcessBlock, $Context.Ast.EndBlock |
            Where-Object { $_ } | ForEach-Object { $_.Statements })
    if (-not (Test-PreferenceSet -Statement $top -State $true))
    {
        $functions = @(Get-PowerShellRuleNode -Context $Context -Type FunctionDefinitionAst |
                ForEach-Object { $_.Name -replace '^\w+:', '' })
        $calls = foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
        {
            $first = $command.CommandElements[0]
            $name = Get-PowerShellRuleCommandName -Command $command
            if (Test-EngineCall -Command $command)
            {
                $command
            }
            elseif ($command.InvocationOperator -ne 'Dot' -and
                $first -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                $name -and $name -notmatch '[-\\/:]|\.ps1\z' -and $name -notin $functions -and
                $name -notin $script:BuiltInFunctions -and
                -not $ExecutionContext.SessionState.InvokeCommand.GetCommand(
                    $name, [System.Management.Automation.CommandTypes]::Alias))
            {
                $command
            }
        }
        $call = @($calls | Sort-Object { $_.Extent.StartOffset }) | Select-Object -First 1
        if ($call)
        {
            New-PowerShellRuleFinding -Extent $call.Extent -Message 'Set $PSNativeCommandUseErrorActionPreference = $true at the top level of the file, because a failed program otherwise goes unnoticed.'
        }
    }

    $reported = [System.Collections.Generic.List[object]]::new()
    foreach ($variable in Get-PowerShellRuleNode -Context $Context -Type VariableExpressionAst)
    {
        if ($variable.VariablePath.UserPath -notmatch '^(global:)?LASTEXITCODE\z' -or
            ($variable.Parent -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $variable.Parent.Left -eq $variable))
        {
            continue
        }
        $functions = @(Get-PowerShellRuleFunction -Node $variable)
        if ($functions.Count -eq 0 -or $reported.Contains($functions[0]))
        {
            continue
        }
        # A function inside another one inherits the variable, so each of them may set it
        $handled = $false
        foreach ($function in $functions)
        {
            $assignments = @($function.Body.FindAll(
                    { param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true))
            $handled = $handled -or (Test-PreferenceSet -Statement $assignments -State $false)
        }
        if (-not $handled)
        {
            $reported.Add($functions[0])
            New-PowerShellRuleFinding -Extent $variable.Extent -Message 'Set $PSNativeCommandUseErrorActionPreference = $false in the function that reads $LASTEXITCODE, because a failed program otherwise ends it before the read.'
        }
    }
}

function Find-UseIntegerExitCodeFinding
{
    <#
    .SYNOPSIS
    The exit statements whose code is not clearly a number.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $integer = 'int', 'int32', 'System.Int32'
    $typed = @(
        foreach ($assignment in Get-PowerShellRuleNode -Context $Context -Type AssignmentStatementAst)
        {
            # An attribute such as [ValidateRange()] can stand in front of the type and behind it
            $target = $assignment.Left
            $type = @(
                while ($target -is [System.Management.Automation.Language.AttributedExpressionAst])
                {
                    if ($target -is [System.Management.Automation.Language.ConvertExpressionAst])
                    {
                        $target.Type.TypeName.FullName
                    }
                    $target = $target.Child
                }
            )
            if ($type.Count -eq 1 -and $type[0] -in $integer -and
                $target -is [System.Management.Automation.Language.VariableExpressionAst])
            {
                $target.VariablePath.UserPath -replace '^\w+:', ''
            }
        }
        foreach ($parameter in Get-PowerShellRuleNode -Context $Context -Type ParameterAst)
        {
            if ($parameter.StaticType -eq [int])
            {
                $parameter.Name.VariablePath.UserPath
            }
        }
    )

    foreach ($statement in Get-PowerShellRuleNode -Context $Context -Type ExitStatementAst)
    {
        if ($null -eq $statement.Pipeline)
        {
            continue
        }
        $value = $statement.Pipeline
        while ($value -is [System.Management.Automation.Language.PipelineAst] -and
            $value.PipelineElements.Count -eq 1 -and
            $value.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst])
        {
            $value = $value.PipelineElements[0].Expression
            if ($value -is [System.Management.Automation.Language.ParenExpressionAst])
            {
                $value = $value.Pipeline
            }
        }
        $isNumber = ($value -is [System.Management.Automation.Language.ConstantExpressionAst] -and
            $value.StaticType -in [int], [long]) -or
        ($value -is [System.Management.Automation.Language.ConvertExpressionAst] -and
        $value.Type.TypeName.FullName -in $integer)
        if ($value -is [System.Management.Automation.Language.VariableExpressionAst])
        {
            $name = $value.VariablePath.UserPath -replace '^\w+:', ''
            $isNumber = $name -eq 'LASTEXITCODE' -or $name -in $typed
        }
        if (-not $isNumber)
        {
            New-PowerShellRuleFinding -Extent $statement.Extent -Message 'End with a number, $LASTEXITCODE or a variable of the type [int] after exit, because anything else becomes the code 0 or 1.'
        }
    }
}

Export-ModuleMember -Function Find-UseNonInteractiveFinding, Find-UseNativeErrorActionFinding,
Find-UseIntegerExitCodeFinding
