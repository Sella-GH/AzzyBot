# The rules of our own for the parameters of commands and methods.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PowerShellRuleContext.psm1')

# The cmdlets that have -LiteralPath and take a value by position as -Path or -FilePath, in Select-String after the pattern
$script:PathByPosition = @(
    'Add-Content', 'Clear-Content', 'Clear-Item', 'Clear-ItemProperty', 'Compress-Archive', 'Convert-Path',
    'ConvertFrom-Markdown', 'Copy-Item', 'Copy-ItemProperty', 'Expand-Archive', 'Export-Alias', 'Export-Clixml',
    'Export-Csv', 'Format-Hex', 'Get-Acl', 'Get-AuthenticodeSignature', 'Get-ChildItem', 'Get-Content', 'Get-FileHash',
    'Get-Item', 'Get-ItemProperty', 'Get-ItemPropertyValue', 'Get-PfxCertificate', 'Import-Alias', 'Import-Clixml',
    'Import-Csv', 'Import-PowerShellDataFile', 'Invoke-Item', 'Move-Item', 'Move-ItemProperty', 'New-ItemProperty',
    'Out-File', 'Push-Location', 'Remove-Item', 'Remove-ItemProperty', 'Rename-Item', 'Rename-ItemProperty',
    'Resolve-Path', 'Select-String', 'Set-Acl', 'Set-AuthenticodeSignature', 'Set-Content', 'Set-Item',
    'Set-ItemProperty', 'Set-Location', 'Show-Markdown', 'Split-Path', 'Start-Transcript', 'Tee-Object', 'Test-Path',
    'Unblock-File'
)
# The cmdlets that have -LiteralPath and take a value by position as something else
$script:PathByName = 'Add-Type', 'Get-CmsMessage', 'Protect-CmsMessage', 'Select-Xml', 'Start-Job', 'Test-Json', 'Unprotect-CmsMessage'
# The switches of these cmdlets, because every other parameter takes the value behind it
$script:PathCommandSwitches = @(
    'AllMatches', 'Append', 'AsByteStream', 'AsVT100EncodedString', 'Audit', 'CaseSensitive', 'Confirm', 'Container',
    'Debug', 'Directory', 'Extension', 'FetchExternalReference', 'File', 'FollowSymlink', 'Force', 'Hidden',
    'IgnoreWarnings', 'IncludeContext', 'IncludeInvocationHeader', 'IncludeTotalCount', 'IncludeTypeInformation',
    'IsAbsolute', 'IsValid', 'Leaf', 'LeafBase', 'List', 'NoClobber', 'NoEmphasis', 'NoHeader', 'NoNewline',
    'NoPromptForPassword', 'NoQualifier', 'NotMatch', 'NoTypeInformation', 'Parent', 'PassThru', 'Qualifier', 'Quiet',
    'Raw', 'ReadOnly', 'Recurse', 'Relative', 'Resolve', 'RunAs32', 'SimpleMatch', 'SkipLimitCheck', 'System',
    'Update', 'UseBrowser', 'UseCulture', 'UseMinimalHeader', 'Verbose', 'Wait', 'WhatIf'
)

function Find-SplatKey
{
    # The keys that the splatted variables of a command hand on, and whether the file shows all of them
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [System.Management.Automation.Language.CommandAst]$Command
    )

    $keys = [System.Collections.Generic.List[string]]::new()
    $hidden = $false
    $scope = @(Get-PowerShellRuleFunction -Node $Command) | Select-Object -First 1
    foreach ($splat in $Command.CommandElements)
    {
        if ($splat -isnot [System.Management.Automation.Language.VariableExpressionAst] -or -not $splat.Splatted)
        {
            continue
        }
        $name = $splat.VariablePath.UserPath
        $literal = $false
        foreach ($assignment in Get-PowerShellRuleNode -Context $Context -Type AssignmentStatementAst)
        {
            if ((@(Get-PowerShellRuleFunction -Node $assignment) | Select-Object -First 1) -ne $scope)
            {
                continue
            }
            $target = $assignment.Left
            while ($target -is [System.Management.Automation.Language.AttributedExpressionAst])
            {
                $target = $target.Child
            }
            if ($target -is [System.Management.Automation.Language.VariableExpressionAst] -and
                $target.VariablePath.UserPath -eq $name)
            {
                $value = $assignment.Right
                if ($value -is [System.Management.Automation.Language.CommandExpressionAst])
                {
                    $value = $value.Expression
                }
                while ($value -is [System.Management.Automation.Language.ConvertExpressionAst])
                {
                    $value = $value.Child
                }
                if ($value -isnot [System.Management.Automation.Language.HashtableAst])
                {
                    $hidden = $true
                    continue
                }
                $literal = $true
                foreach ($pair in $value.KeyValuePairs)
                {
                    if ($pair.Item1 -is [System.Management.Automation.Language.StringConstantExpressionAst])
                    {
                        $keys.Add($pair.Item1.Value)
                    }
                    else
                    {
                        $hidden = $true
                    }
                }
            }
            elseif (($target -is [System.Management.Automation.Language.IndexExpressionAst] -and
                    "$($target.Target)" -eq "`$$name") -or
                ($target -is [System.Management.Automation.Language.MemberExpressionAst] -and
                "$($target.Expression)" -eq "`$$name"))
            {
                $key = if ($target -is [System.Management.Automation.Language.IndexExpressionAst]) { $target.Index }
                else { $target.Member }
                if ($key -is [System.Management.Automation.Language.StringConstantExpressionAst])
                {
                    $keys.Add($key.Value)
                }
                else
                {
                    $hidden = $true
                }
            }
        }
        foreach ($call in Get-PowerShellRuleNode -Context $Context -Type InvokeMemberExpressionAst)
        {
            if ("$($call.Expression)" -eq "`$$name" -and "$($call.Member)" -eq 'Add' -and $call.Arguments.Count -eq 2)
            {
                if ($call.Arguments[0] -is [System.Management.Automation.Language.StringConstantExpressionAst])
                {
                    $keys.Add($call.Arguments[0].Value)
                }
                else
                {
                    $hidden = $true
                }
            }
        }
        # A parameter or a variable of another scope has no hashtable here
        if (-not $literal)
        {
            $hidden = $true
        }
    }

    return [pscustomobject]@{ Key = $keys.ToArray(); Hidden = $hidden }
}

function Test-CommandValue
{
    # Whether a command gets a value for a parameter, by its name or in a splatted hashtable, or may get it where the file does not show it
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context,

        [Parameter(Mandatory)]
        [System.Management.Automation.Language.CommandAst]$Command,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [int]$MinimumLength,

        [string]$Alias = ''
    )

    if (@(Get-PowerShellRuleParameter -Command $Command -Name $Name -MinimumLength $MinimumLength).Count -gt 0)
    {
        return $true
    }
    if ($Alias -and
        @(Get-PowerShellRuleParameter -Command $Command -Name $Alias -MinimumLength $Alias.Length).Count -gt 0)
    {
        return $true
    }
    $splat = Find-SplatKey -Context $Context -Command $Command
    if ($splat.Hidden)
    {
        return $true
    }
    foreach ($key in $splat.Key)
    {
        if ($key -eq $Alias -or ($key.Length -ge $MinimumLength -and $Name -match "^$([regex]::Escape($key))"))
        {
            return $true
        }
    }

    return $false
}

function Find-PathValue
{
    # What a command of those lists gets for its path, by name or by position, and nothing where it has -LiteralPath
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.Ast])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.CommandAst]$Command,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $given = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $positional = [System.Collections.Generic.List[System.Management.Automation.Language.Ast]]::new()
    $named = $null
    $elements = $Command.CommandElements
    for ($index = 1; $index -lt $elements.Count; $index++)
    {
        $element = $elements[$index]
        if ($element -isnot [System.Management.Automation.Language.CommandParameterAst])
        {
            if (-not ($element -is [System.Management.Automation.Language.VariableExpressionAst] -and $element.Splatted))
            {
                $positional.Add($element)
            }
            continue
        }
        $parameter = $element.ParameterName
        if ($parameter -match '^(Lit|LP\z|PSPath\z)')
        {
            return
        }
        $value = $element.Argument
        # -Name is a switch of Get-ChildItem only
        $isSwitch = $parameter -in $script:PathCommandSwitches -or ($parameter -eq 'Name' -and $Name -eq 'Get-ChildItem')
        if ($null -eq $value -and -not $isSwitch -and $index + 1 -lt $elements.Count -and
            $elements[$index + 1] -isnot [System.Management.Automation.Language.CommandParameterAst])
        {
            $index++
            $value = $elements[$index]
        }
        $null = $given.Add($parameter)
        if ($parameter -in 'Path', 'FilePath')
        {
            $named = $value
        }
    }

    if ($given.Contains('Path') -or $given.Contains('FilePath'))
    {
        return $named
    }
    if ($Name -notin $script:PathByPosition)
    {
        return
    }
    $place = if ($Name -eq 'Select-String' -and -not $given.Contains('Pattern')) { 1 } else { 0 }
    if ($positional.Count -gt $place)
    {
        return $positional[$place]
    }
}

function Test-WrittenPath
{
    # Whether a value is a text or a list of texts that the script writes itself, or holds a pattern of the script
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.Ast]$Value
    )

    if ($Value -is [System.Management.Automation.Language.ConstantExpressionAst])
    {
        return $true
    }
    if ($Value -is [System.Management.Automation.Language.ArrayLiteralAst] -and
        @($Value.Elements |
                Where-Object { $_ -isnot [System.Management.Automation.Language.ConstantExpressionAst] }).Count -eq 0)
    {
        return $true
    }
    $pattern = $Value.Find({
            param($node)
            ($node -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
            $node -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) -and $node.Value -match '[*?]'
        }, $true)

    return $null -ne $pattern
}

function Find-UseLiteralPathFinding
{
    <#
    .SYNOPSIS
    The paths from a variable or an expression that a cmdlet reads as a pattern although it has -LiteralPath.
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

    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        $name = Get-PowerShellRuleCommandName -Command $command
        if ($name -notin $script:PathByPosition -and $name -notin $script:PathByName)
        {
            continue
        }
        # Split-Path only reads the text, and takes -LiteralPath with none of its parts, so it matters only where it looks for the file
        if ($name -eq 'Split-Path' -and
            @(Get-PowerShellRuleParameter -Command $command -Name Resolve -MinimumLength 3).Count -eq 0)
        {
            continue
        }
        $value = Find-PathValue -Command $command -Name $name
        if ($null -ne $value -and -not (Test-WrittenPath -Value $value))
        {
            New-PowerShellRuleFinding -Extent $value.Extent -Message "Give $name this path with -LiteralPath, because it otherwise reads *, ? and [ in it as a pattern."
        }
    }
}

function Find-UseWebTimeoutFinding
{
    <#
    .SYNOPSIS
    The web calls that lack one of the two time limits.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        $name = Get-PowerShellRuleCommandName -Command $command
        if ($name -notin 'Invoke-WebRequest', 'Invoke-RestMethod')
        {
            continue
        }
        $asked = @{ Context = $Context; Command = $command; MinimumLength = 4 }
        $connection = Test-CommandValue @asked -Name ConnectionTimeoutSeconds -Alias TimeoutSec
        if (-not ($connection -and (Test-CommandValue @asked -Name OperationTimeoutSeconds)))
        {
            New-PowerShellRuleFinding -Extent $command.Extent -Message "Give $name both -ConnectionTimeoutSeconds and -OperationTimeoutSeconds, because it otherwise can wait without an end."
        }
    }
}

function Find-AvoidSkipCertificateCheckFinding
{
    <#
    .SYNOPSIS
    The places that switch the check of a certificate off.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    $message = 'Trust the certificate of the server instead of switching its check off with SkipCertificateCheck.'
    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        foreach ($parameter in Get-PowerShellRuleParameter -Command $command -Name SkipCertificateCheck -MinimumLength 5)
        {
            if ("$($parameter.Argument)" -ne '$false')
            {
                New-PowerShellRuleFinding -Extent $parameter.Extent -Message $message
            }
        }
    }
    foreach ($table in Get-PowerShellRuleNode -Context $Context -Type HashtableAst)
    {
        foreach ($pair in $table.KeyValuePairs)
        {
            if ($pair.Item1 -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                $pair.Item1.Value -eq 'SkipCertificateCheck' -and "$($pair.Item2)" -ne '$false')
            {
                New-PowerShellRuleFinding -Extent $pair.Item1.Extent -Message $message
            }
        }
    }
}

function Find-UseJsonDepthFinding
{
    <#
    .SYNOPSIS
    The calls of ConvertTo-Json without a depth.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        if ((Get-PowerShellRuleCommandName -Command $command) -eq 'ConvertTo-Json' -and
            -not (Test-CommandValue -Context $Context -Command $command -Name Depth -MinimumLength 3))
        {
            New-PowerShellRuleFinding -Extent $command.Extent -Message 'Give ConvertTo-Json a -Depth, because it otherwise writes only two levels.'
        }
    }
}

function Find-AvoidReadHostFinding
{
    <#
    .SYNOPSIS
    The calls of Read-Host.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($command in Get-PowerShellRuleNode -Context $Context -Type CommandAst)
    {
        if ((Get-PowerShellRuleCommandName -Command $command) -eq 'Read-Host')
        {
            New-PowerShellRuleFinding -Extent $command.Extent -Message 'Take the value as a parameter or stop with an error that names it, instead of asking with Read-Host.'
        }
    }
}

function Find-AvoidEnvironmentMethodFinding
{
    <#
    .SYNOPSIS
    The calls of SetEnvironmentVariable that change the process.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Extent, the place, and Message, which says what to write instead.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Context
    )

    foreach ($call in Get-PowerShellRuleNode -Context $Context -Type InvokeMemberExpressionAst)
    {
        if (-not $call.Static -or "$($call.Member)" -ne 'SetEnvironmentVariable' -or
            $call.Expression -isnot [System.Management.Automation.Language.TypeExpressionAst] -or
            $call.Expression.TypeName.FullName -notin 'Environment', 'System.Environment')
        {
            continue
        }
        $count = @($call.Arguments).Count
        if ($count -eq 2 -or ($count -eq 3 -and "$($call.Arguments[2])" -match '^([''"]Process[''"]|\[[\w.]*EnvironmentVariableTarget\]::Process)\z'))
        {
            New-PowerShellRuleFinding -Extent $call.Extent -Message 'Set the variable with $env: or Set-Item -LiteralPath "Env:$name", because SetEnvironmentVariable leaves an empty variable behind.'
        }
    }
}

Export-ModuleMember -Function Find-UseLiteralPathFinding, Find-UseWebTimeoutFinding,
Find-AvoidSkipCertificateCheckFinding, Find-UseJsonDepthFinding, Find-AvoidReadHostFinding,
Find-AvoidEnvironmentMethodFinding
