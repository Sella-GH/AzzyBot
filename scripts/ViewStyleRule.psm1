# The rule view-style: what a view of a WinUI or an Avalonia application writes that the compiler accepts and the rules for its look refuse.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'ConventionMarkup.psm1')

# An element without a default style, so a style of it has nothing to build on
$script:PlainElement = @(
    'Border', 'Canvas', 'ContentPresenter', 'Decorator', 'DockPanel', 'Ellipse', 'FontIcon', 'Grid', 'Image',
    'ItemsRepeater', 'Line', 'Panel', 'Path', 'Rectangle', 'RelativePanel', 'RichTextBlock', 'StackPanel', 'SymbolIcon',
    'TextBlock', 'UniformGrid', 'Viewbox', 'WrapPanel')

# The attributes of an element, whose values may hold an angle bracket
$script:Attributes = '(?:[^>"]|"[^"]*")*'
# What stands before the value of a property: its attribute, or the setter of a style with its two attributes in any order
$script:PropertyStart = '\b(?:{0}=|Property="(?:[\w.]+\.)?{0}"\s+Value=|Value=(?="[^"]*"\s+Property="(?:[\w.]+\.)?{0}"))'
$script:FontSize = "$($script:PropertyStart -f 'FontSize')`"(?<value>\d+(?:\.\d+)?)`""
$script:SemiBold = "$($script:PropertyStart -f 'FontWeight')`"(?:SemiBold|DemiBold)`""

# The patterns that count in every view, and those that belong to the bindings of one toolkit
$script:CommonPattern = @(
    @{
        Pattern = '<(?:Bold|Italic)[\s>]|' +
        "$($script:PropertyStart -f 'FontStyle')`"(?:Italic|Oblique)`"|" +
        "$($script:PropertyStart -f 'FontWeight')`"(?:Bold|ExtraBold|UltraBold|Black|Heavy|Solid|ExtraBlack|UltraBlack)`""
        Message = 'Bold and italic text is hard to read in some languages. Emphasis has the FontWeight SemiBold.'
    }
    @{
        Pattern = "$($script:PropertyStart -f 'CornerRadius')`"\s*(?!0(?:[,\s]+0)*\s*`")[\d.][^`"]*`""
        Message = 'A corner takes the resource ControlCornerRadius or OverlayCornerRadius and no number.'
    }
)
$script:BindingPattern = @{
    '.xaml' = @(
        @{
            Pattern = '\{Binding[\s}]'
            Message = 'A Binding finds its path only at run time. Use x:Bind, or say in a waiver why it cannot express this.'
        }
    )
    '.axaml' = @(
        @{
            Pattern = '[{<]ReflectionBinding[\s}/>]'
            Message = 'A ReflectionBinding finds its path only at run time. Use Binding with an x:DataType, or say in a waiver why it cannot express this.'
        }
        @{
            Pattern = '\bx:CompileBindings="(?i:False)"'
            Message = 'Without compiled bindings a path is found only at run time. Remove this attribute, or say in a waiver why the view needs it.'
        }
    )
}

function Find-SmallText
{
    <#
    .SYNOPSIS
    The places of a view with a text below 12 pixels, or below 14 in semibold, in an element and in the setters of a style.
    .DESCRIPTION
    The FontSize of an icon is the size of a picture and not of a text.
    .OUTPUTS
    System.Collections.Hashtable with Position and Message.
    #>
    [OutputType([hashtable])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $elements = [regex]::Matches($Text, "<(?!Setter\s|(?:\w+:)?\w*Icon(?:Source)?\s)[\w.:]+\s$script:Attributes>")
    # The start of each style, with whether it is one for icons, and its end, because a style can stand in another one
    $open = [System.Collections.Generic.Stack[bool]]::new()
    $styles = foreach ($tag in [regex]::Matches($Text, "<(?:Style|ControlTheme)\s$script:Attributes(?<!/)>|</(?:Style|ControlTheme)>"))
    {
        if ($tag.Value -cmatch '^</')
        {
            $null = $open.Count -gt 0 -and $open.Pop()
        }
        else
        {
            # A selector such as "^:pointerover" is for the control of the outer style, and one with a space for an element in it
            $inherits = $open.Count -gt 0 -and $open.Peek() -and $tag.Value -match '\bSelector="\^[^\s">]*"'
            $open.Push($inherits -or $tag.Value -match '\b(?:TargetType|Selector)="[^"]*Icon(?:Source)?\b')
        }
        [pscustomobject]@{ Index = $tag.Index; IsIcon = $open.Count -gt 0 -and $open.Peek() }
    }
    $setters = foreach ($match in [regex]::Matches($Text, "(?:<Setter\s$script:Attributes/>\s*)+"))
    {
        $style = $styles | Where-Object { $_.Index -lt $match.Index } | Select-Object -Last 1
        if (-not $style -or -not $style.IsIcon)
        {
            $match
        }
    }

    foreach ($match in @($elements) + @($setters))
    {
        $size = [regex]::Match($match.Value, $script:FontSize)
        $least = $match.Value -match $script:SemiBold ? 14 : 12
        if ($size.Success -and [double]::Parse($size.Groups['value'].Value, [cultureinfo]::InvariantCulture) -lt $least)
        {
            @{
                Position = $match.Index + $size.Index
                Message = "A text is at least 12 pixels high, or 14 in semibold, and this one has $($size.Groups['value'].Value)."
            }
        }
    }
}

function Find-ViewStyleFinding
{
    <#
    .SYNOPSIS
    The places of a view with a binding that is resolved at run time, a style without BasedOn, bold, italic or small text, or a corner radius as a number, and in WinUI a theme dictionary without HighContrast.
    .PARAMETER Extension
    The extension of the view: .xaml for WinUI and .axaml for Avalonia.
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
        [ValidateSet('.xaml', '.axaml')]
        [string]$Extension
    )

    $text = Get-MarkupText -Lines $Lines
    $places = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in $script:CommonPattern + $script:BindingPattern[$Extension])
    {
        foreach ($match in [regex]::Matches($text, $entry.Pattern))
        {
            $places.Add(@{ Position = $match.Index; Message = $entry.Message })
        }
    }
    $places.AddRange(@(Find-SmallText -Text $text))

    # A Style of Avalonia adds to the look of a control, and only its ControlTheme replaces it
    $element, $label = $Extension -eq '.axaml' ? @('ControlTheme', 'ControlTheme') : @('Style', 'style')
    # WinUI has no x:Type, and in a view of WPF, which has it, a style keeps the default look by itself
    $name = $Extension -eq '.axaml' ? '(?:\{x:Type\s+)?(?<name>\w+)\s*\}?' : '(?<name>\w+)'
    foreach ($match in [regex]::Matches($text, "<$element\s$script:Attributes>"))
    {
        $target = [regex]::Match($match.Value, "\bTargetType=`"$name`"")
        if ($target.Success -and $target.Groups['name'].Value -notin $script:PlainElement -and
            $match.Value -notmatch '\bBasedOn=')
        {
            $message = "The $label of $($target.Groups['name'].Value) has no BasedOn, so the control loses its default look."
            $places.Add(@{ Position = $match.Index; Message = $message })
        }
    }

    # Avalonia has no variant for a contrast theme, so its dictionaries need none
    if ($Extension -eq '.xaml')
    {
        foreach ($match in [regex]::Matches($text, '(?s)<ResourceDictionary\.ThemeDictionaries>.*?</ResourceDictionary\.ThemeDictionaries>'))
        {
            if ($match.Value -notmatch 'x:Key="HighContrast"')
            {
                $message = 'The theme dictionaries have none for HighContrast, so a contrast theme gets the colours of another one.'
                $places.Add(@{ Position = $match.Index; Message = $message })
            }
        }
    }

    $found = foreach ($place in $places)
    {
        $line = Get-MarkupLine -Text $text -Position $place.Position
        New-ConventionFinding -LineNumber $line -Rule 'view-style' -Message $place.Message
    }

    return [object[]]@($found)
}

Export-ModuleMember -Function Find-ViewStyleFinding
