# The rule editorconfig-override: no section for every file after the shared settings of .editorconfig changes what a shell, a hook, a Dockerfile or the command prompt needs.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')

$script:SharedEnd = '# Shared settings: end'
$script:Section = [regex]::new('^\s*\[(?<glob>.+)\]\s*(?:[#;].*)?\z')
$script:Property = [regex]::new(
    '^\s*(?<name>end_of_line|indent_style|indent_size)\s*=\s*(?<value>[^\s#;]+)', 'IgnoreCase')

# What the shared settings say about the files that need a value of their own, by the pattern of their section
$script:Shell = @{ end_of_line = 'lf'; indent_style = 'space'; indent_size = '2' }
$script:Needed = [ordered]@{
    '*.sh' = $script:Shell
    '.githooks/*' = $script:Shell
    'Dockerfile' = @{ end_of_line = 'lf' }
    '*.Dockerfile' = @{ end_of_line = 'lf' }
    '*.cmd' = @{ end_of_line = 'crlf' }
    '*.bat' = @{ end_of_line = 'crlf' }
}

function Expand-SectionGlob
{
    <#
    .SYNOPSIS
    The patterns that a section names, one for each choice of its braces, with **/*.sh and **.sh written as *.sh.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Glob
    )

    # The innermost braces first, so that nested ones need nothing of their own
    $braces = [regex]::Match($Glob, '\{(?<choices>[^{}]*)\}')
    if (-not $braces.Success)
    {
        return $Glob -creplace '^\*\*/', '' -creplace '\*\*', '*'
    }
    foreach ($choice in $braces.Groups['choices'].Value.Split(','))
    {
        Expand-SectionGlob -Glob $Glob.Remove($braces.Index, $braces.Length).Insert($braces.Index, $choice.Trim())
    }
}

function Find-EditorconfigOverrideFinding
{
    <#
    .SYNOPSIS
    The settings of a section [*] after the shared settings that change the line endings or the indent of scripts, hooks and Dockerfiles.
    .DESCRIPTION
    The last section that matches a file wins, so a later section that names the pattern of the files and sets the value again settles it.
    One for a single file or folder does not, because the other files keep the wrong value.
    The pattern stands alone or in a list in braces, such as [*.{cmd,bat}] or [{*.sh,.githooks/*}]. Any other form, such as a set of characters, does not settle it, and the message says which patterns to write.
    A file without the end marker of the shared settings has none that could be overridden.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, which is empty, Line, Rule, Message and AlsoLine, which is 0.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    if ([System.IO.Path]::GetFileName($RelativePath) -ne '.editorconfig')
    {
        return @()
    }
    $end = [array]::FindIndex($Lines, [System.Predicate[string]] { param($line) $line.TrimEnd() -ceq $script:SharedEnd })
    if ($end -lt 0)
    {
        return @()
    }

    # What a section for every file changed last, by the pattern of the files and the setting
    $changed = [ordered]@{}
    $globs = @()
    for ($n = $end + 1; $n -lt $Lines.Count; $n++)
    {
        $section = $script:Section.Match($Lines[$n])
        if ($section.Success)
        {
            $globs = @(Expand-SectionGlob -Glob $section.Groups['glob'].Value)
            continue
        }
        $property = $script:Property.Match($Lines[$n])
        if (-not $property.Success)
        {
            continue
        }

        $name = $property.Groups['name'].Value.ToLowerInvariant()
        $value = $property.Groups['value'].Value.ToLowerInvariant()
        $everyFile = $globs -ccontains '*'
        foreach ($files in $script:Needed.Keys)
        {
            $needed = $script:Needed[$files][$name]
            if (-not $needed -or -not ($everyFile -or $globs -ccontains $files))
            {
                continue
            }
            $key = "${files}:$name"
            if ($value -ceq $needed)
            {
                $changed.Remove($key)
            }
            elseif ($everyFile)
            {
                $changed.Remove($key)
                $changed[$key] = @{ Line = $n + 1; Files = $files; Setting = "$name = $needed" }
            }
        }
    }

    return @($changed.Values | Group-Object { $_.Line }, { $_.Setting } | ForEach-Object {
            $message = "This section also matches $($_.Group.Files -join ', '), which need $($_.Group[0].Setting): name the files that the section is for, or set the value again in a section with these patterns after it."
            New-ConventionFinding -LineNumber $_.Group[0].Line -Rule 'editorconfig-override' -Message $message
        })
}

Export-ModuleMember -Function Find-EditorconfigOverrideFinding
