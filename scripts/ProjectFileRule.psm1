# The rule project-file: what a project, props or targets file does without a message of the build when it goes wrong.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'ConventionMarkup.psm1')

# The targets of the SDK that a file of a project replaces when it gives a target of its own the same name
$script:SdkTarget = @(
    'Build', 'Rebuild', 'Clean', 'Restore', 'Compile', 'CoreCompile', 'Publish', 'Pack', 'VSTest', 'Test',
    'BeforeBuild', 'AfterBuild', 'BeforeRebuild', 'AfterRebuild', 'BeforeClean', 'AfterClean', 'BeforeCompile',
    'AfterCompile', 'BeforePublish', 'AfterPublish', 'BeforeResolveReferences', 'AfterResolveReferences',
    'BeforeResGen', 'AfterResGen')

function Get-OwnBuildName
{
    <#
    .SYNOPSIS
    The names with an underscore at the start that a build file defines itself: targets, properties and items.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $pattern = '<Target\s[^>]*?\bName="(?<name>_\w+)"|<(?<name>_\w+)(?=[\s/>])|\b(?:ItemName|PropertyName)="(?<name>_\w+)"'
    $names = foreach ($match in [regex]::Matches((Get-MarkupText -Lines $Lines), $pattern))
    {
        $match.Groups['name'].Value
    }

    return [string[]]@($names | Sort-Object -Unique)
}

function Find-ProjectFileFinding
{
    <#
    .SYNOPSIS
    The places of a build file that use a build event, replace a target of the SDK, read an internal name or embed a file whose culture is not said.
    .DESCRIPTION
    OwnName holds the names that the build files of the repository define, from Get-OwnBuildName.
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

        [AllowEmptyCollection()]
        [string[]]$OwnName = @()
    )

    $text = Get-MarkupText -Lines $Lines
    $places = [System.Collections.Generic.List[object]]::new()
    foreach ($match in [regex]::Matches($text, '<(?<name>PreBuildEvent|PostBuildEvent)[\s>]'))
    {
        $message = "$($match.Groups['name'].Value) runs before macros such as `$(ProjectDir) have a value. " +
        'Write a target with BeforeTargets or AfterTargets.'
        $places.Add(@{ Position = $match.Index; Message = $message })
    }

    foreach ($match in [regex]::Matches($text, '<Target\s[^>]*?\bName="(?<name>[^"]+)"'))
    {
        $name = $match.Groups['name'].Value
        if ($name -in $script:SdkTarget)
        {
            $message = "The target $name replaces the one of the SDK without a message. " +
            'Give it a name of its own and hook it in with BeforeTargets or AfterTargets.'
            $places.Add(@{ Position = $match.Index; Message = $message })
        }
    }

    $uses = [System.Collections.Generic.List[object]]::new()
    foreach ($match in [regex]::Matches($text, '[$@]\(\s*(?<name>_\w+)'))
    {
        $uses.Add(@{ Position = $match.Index; Name = $match.Groups['name'].Value })
    }

    foreach ($list in [regex]::Matches($text, '\b(?:BeforeTargets|AfterTargets|DependsOnTargets)="[^"]*"'))
    {
        foreach ($match in [regex]::Matches($list.Value, '(?<=["\s;])_\w+'))
        {
            $uses.Add(@{ Position = $list.Index + $match.Index; Name = $match.Value })
        }
    }

    foreach ($use in $uses)
    {
        if ($use.Name -notin $OwnName)
        {
            $message = "$($use.Name) is internal to the SDK or a package, and nothing reports it when the name goes. " +
            'Use a public name, or say in a waiver what breaks without it.'
            $places.Add(@{ Position = $use.Position; Message = $message })
        }
    }

    foreach ($match in [regex]::Matches($text, '<EmbeddedResource\s(?:[^>"]|"[^"]*")*>'))
    {
        $element = $match.Value
        if ($element -cnotmatch '/>\z')
        {
            $end = $text.IndexOf('</EmbeddedResource>', $match.Index, [System.StringComparison]::Ordinal)
            $element = $end -lt 0 ? $element : $text.Substring($match.Index, $end - $match.Index)
        }

        $include = [regex]::Match($element, '\bInclude="(?<value>[^"]*)"')
        $other = @($include.Groups['value'].Value.Split(';') | Where-Object { $_.Trim() -and $_.Trim() -notlike '*.resx' })
        $saysCulture = $element -match '\bWithCulture\s*(?:="|>)\s*false|\bCulture\s*[=>]'
        if ($include.Success -and $other.Count -gt 0 -and -not $saysCulture)
        {
            $message = "The embedded file $($other[0].Trim()) does not say its culture, " +
            'so a name such as words.de.txt moves it to a satellite assembly without a message. Set WithCulture="false" or Culture.'
            $places.Add(@{ Position = $match.Index; Message = $message })
        }
    }

    $found = foreach ($place in $places)
    {
        $line = Get-MarkupLine -Text $text -Position $place.Position
        New-ConventionFinding -LineNumber $line -Rule 'project-file' -Message $place.Message
    }

    return [object[]]@($found)
}

Export-ModuleMember -Function Find-ProjectFileFinding, Get-OwnBuildName
