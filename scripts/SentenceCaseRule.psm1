# The rule sentence-case: the labels of English interface text are in sentence case.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LanguageFile.psm1')
Import-Module (Join-Path $PSScriptRoot 'SiteLabel.psm1')

# The properties that hold a label. The controls of MAUI have Text where those of the other toolkits have Content
$script:LabelProperty = 'Content|Header|Title|Label|OnContent|OffContent'
$script:MauiProperty = "$script:LabelProperty|Text|Placeholder"
$script:MauiNamespace = 'http://schemas.microsoft.com/dotnet/2021/maui'
# The menu bar of the Mac has Title Case, so a key that starts with MacMenu names no label of this rule
$script:MacMenuName = [regex]::new('^MacMenu')
$script:LabelName = [regex]::new("\.(?:$script:LabelProperty)$")
# What starts anew inside a text of a website: a numbered heading, and the parts of a title such as "Settings - Example"
$script:SitePart = [regex]::new('^(?:\d+\.)+\d*\s+|\s[-\u2013\u2014|\u00B7\u2022]\s+')
$script:Message = '{0} is a label and needs sentence case: "{1}". A name keeps its capitals when conventions.names in scripts/checks.json lists it.'

function Get-KeptPosition
{
    <#
    .SYNOPSIS
    The positions of a text that belong to one of the names, which keep their capitals.
    #>
    [OutputType([int[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$KeptName
    )

    $kept = [System.Collections.Generic.List[int]]::new()
    foreach ($entry in $KeptName)
    {
        foreach ($match in [regex]::Matches($Text, "(?<![\p{L}\p{N}])$([regex]::Escape($entry))(?![\p{L}\p{N}])"))
        {
            $kept.AddRange([int[]]@($match.Index..($match.Index + $match.Length - 1)))
        }
    }

    return $kept.ToArray()
}

function Get-SentenceCaseForm
{
    <#
    .SYNOPSIS
    The sentence case form of a label, or $null when the label has it already.
    .DESCRIPTION
    A word with a capital, a digit or a symbol behind its first letter is an abbreviation or an identifier and stays as it is.
    So does a word of KeptName, and the first word after a colon, an opening bracket or an opening quotation mark, where both forms are right.
    With OpenStart both forms are right for the first word too.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [AllowEmptyCollection()]
        [string[]]$KeptName = @(),

        [switch]$OpenStart
    )

    $label = $Text.Trim()
    $kept = @(Get-KeptPosition -Text $label -KeptName $KeptName)
    $characters = $label.ToCharArray()
    $changed = $false
    # What the next word may be: the start of a sentence needs a capital, and a word that is free may have one
    $starts = -not $OpenStart
    $free = [bool]$OpenStart
    foreach ($token in [regex]::Matches($label, '\S+'))
    {
        $word = [regex]::Match($token.Value, '[\p{L}\p{N}{].*?(?=[^\p{L}\p{N}}]*\z)')
        if ($word.Success -and $word.Value -notmatch '[./@_\\{}\d]')
        {
            $free = $free -or $token.Value -match '^["''(\[\u201C\u2018]'
            foreach ($part in [regex]::Matches($word.Value, '[^-]+'))
            {
                $at = $token.Index + $word.Index + $part.Index
                $first = $characters[$at]
                $mixed = $part.Length -gt 1 -and $part.Value.Substring(1) -cmatch '\p{Lu}'
                # One letter is the word I or the name of a thing, such as a drive
                $single = $part.Value -match '^\p{L}(?:[''\u2019]|\z)'
                if ($mixed -or $at -in $kept)
                {
                    $starts = $false
                    $free = $false
                    continue
                }

                if ($starts -and [char]::IsLower($first))
                {
                    $characters[$at] = [char]::ToUpperInvariant($first)
                    $changed = $true
                }
                elseif (-not $starts -and -not $free -and -not $single -and [char]::IsUpper($first))
                {
                    $characters[$at] = [char]::ToLowerInvariant($first)
                    $changed = $true
                }
                $starts = $false
                $free = $false
            }
        }
        elseif ($word.Success)
        {
            $starts = $false
            $free = $false
        }

        # These abbreviations stand inside a sentence, and dots at the start of a text say that it goes on
        $isInside = $token.Value -match '^[(\["'']*(?:e\.g|i\.e|vs)\.\z' -or
        ($token.Index -eq 0 -and $token.Value -match '^\.+\z')
        $starts = $starts -or (-not $isInside -and $token.Value -match '[.!?]["'')\]\u201D\u2019]*\z')
        $free = $free -or $token.Value -match '(?::|^\|)\z'
    }

    if ($changed)
    {
        return -join $characters
    }

    return $null
}

function Test-SentenceCaseFile
{
    <#
    .SYNOPSIS
    Whether the rule reads a file: an English .resw or .resx file, a view (.xaml or .axaml), or a file of a website with English texts.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    if ([System.IO.Path]::GetExtension($RelativePath) -in '.xaml', '.axaml')
    {
        return $true
    }

    return (Test-SiteFile -RelativePath $RelativePath) -or (Test-LanguageFile -RelativePath $RelativePath)
}

function Test-LabelName
{
    <#
    .SYNOPSIS
    Whether a text of a .resw or .resx file is a label, by its key.
    .DESCRIPTION
    The key of a .resw file ends with the property that shows the text.
    The key of a .resx file is a name for the code, so each of its texts counts.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$Extension
    )

    return -not $script:MacMenuName.IsMatch($Name) -and ($Extension -eq '.resx' -or $script:LabelName.IsMatch($Name))
}

function Find-TextFinding
{
    <#
    .SYNOPSIS
    The labels of an English .resw or .resx file that are not in sentence case.
    .DESCRIPTION
    A text over several lines is no label.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Extension,

        [string[]]$VerbatimName = @(),

        [AllowEmptyCollection()]
        [string[]]$KeptName = @()
    )

    foreach ($entry in Get-LanguageText -Lines $Lines -Extension $Extension)
    {
        if ($entry.KeepsForm -or $entry.Part.Count -ne 1 -or $VerbatimName -ccontains $entry.Name -or
            -not (Test-LabelName -Name $entry.Name -Extension $Extension))
        {
            continue
        }
        $expected = Get-SentenceCaseForm -Text $entry.Part[0].Text -KeptName $KeptName
        if ($expected)
        {
            $caseFinding = @{
                LineNumber = $entry.Part[0].Line
                AlsoLine = $entry.AlsoLine
                Rule = 'sentence-case'
                Message = $script:Message -f $entry.Name, $expected
            }
            New-ConventionFinding @caseFinding
        }
    }
}

function Find-ViewFinding
{
    <#
    .SYNOPSIS
    The labels that a view writes itself and that are not in sentence case.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [AllowEmptyCollection()]
        [string[]]$KeptName = @()
    )

    $found = [System.Collections.Generic.List[object]]::new()
    $isMaui = @($Lines -match [regex]::Escape($script:MauiNamespace)).Count -gt 0
    $property = $isMaui ? $script:MauiProperty : $script:LabelProperty
    $label = [regex]::new("(?<![\w.:-])(?<name>$property)\s*=\s*""(?<value>[^""{]*)""")
    $text = [regex]::Replace(($Lines -join "`n"), '<!--[\s\S]*?-->',
        { param($match) $match.Value -replace '[^\n]', ' ' })
    $markup = $text.Split("`n")
    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        foreach ($attribute in $label.Matches($markup[$n]))
        {
            $text = [System.Net.WebUtility]::HtmlDecode($attribute.Groups['value'].Value)
            $expected = Get-SentenceCaseForm -Text $text -KeptName $KeptName
            if ($expected)
            {
                $message = $script:Message -f $attribute.Groups['name'].Value, $expected
                $found.Add((New-ConventionFinding -LineNumber ($n + 1) -Rule 'sentence-case' -Message $message))
            }
        }
    }

    return $found.ToArray()
}

function Find-SiteFinding
{
    <#
    .SYNOPSIS
    The texts of a website that are not in sentence case, one finding for each line with a wrong word.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Extension,

        [AllowEmptyCollection()]
        [string[]]$KeptName = @()
    )

    $found = [System.Collections.Generic.List[object]]::new()
    foreach ($label in @(Get-SiteLabel -Lines $Lines -Extension $Extension))
    {
        $expected = [System.Text.StringBuilder]::new()
        $from = 0
        $isOpen = $label.OpenStart
        foreach ($part in @($script:SitePart.Matches($label.Text)) + $null)
        {
            $text = $label.Text.Substring($from, ($part ? $part.Index : $label.Text.Length) - $from)
            $form = Get-SentenceCaseForm -Text $text -KeptName $KeptName -OpenStart:$isOpen
            # The form has no protected space at its ends, and every word has to keep its position
            $null = $expected.Append($form ? $text.Replace($text.Trim(), $form) : $text)
            if ($part)
            {
                $null = $expected.Append($part.Value)
                $from = $part.Index + $part.Length
                $isOpen = $isOpen -or $part.Index -gt 0
            }
        }

        foreach ($line in @($label.Word | Group-Object -Property Line))
        {
            $start = $line.Group[0].Index
            $next = $label.Word | Where-Object { $_.Index -gt $line.Group[-1].Index } | Select-Object -First 1
            $length = ($next ? $next.Index : $label.Text.Length) - $start
            $form = $expected.ToString($start, $length)
            if ($form -cne $label.Text.Substring($start, $length))
            {
                $caseFinding = @{
                    LineNumber = $line.Group[0].Line
                    AlsoLine = $label.AlsoLine
                    Rule = 'sentence-case'
                    Message = $script:Message -f $label.Name, $form.Trim()
                }
                $found.Add((New-ConventionFinding @caseFinding))
            }
        }
    }

    return $found.ToArray()
}

function Find-SentenceCaseFinding
{
    <#
    .SYNOPSIS
    The labels of an English file with texts, of a view or of a file of a website that are not in sentence case.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, which is empty, Line, Rule, Message and AlsoLine, the line of the <data> in a file with texts, of the tag in a website and otherwise 0.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Extension,

        [string[]]$VerbatimName = @(),

        [AllowEmptyCollection()]
        [string[]]$KeptName = @()
    )

    if ($Extension -in '.resw', '.resx')
    {
        $textCheck = @{
            Lines = $Lines
            Extension = $Extension
            VerbatimName = $VerbatimName
            KeptName = $KeptName
        }

        return Find-TextFinding @textCheck
    }

    if ($Extension -notin '.xaml', '.axaml')
    {
        return Find-SiteFinding -Lines $Lines -Extension $Extension -KeptName $KeptName
    }

    return Find-ViewFinding -Lines $Lines -KeptName $KeptName
}

Export-ModuleMember -Function @(
    'Find-SentenceCaseFinding', 'Get-SentenceCaseForm', 'Test-SentenceCaseFile')
