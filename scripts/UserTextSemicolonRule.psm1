# The rule user-text-semicolon: no semicolon in text that a person reads, that is the message of an exception, a log message, a diagnostic of the analysers,
# the messages of PowerShell scripts and hooks, the English language files and the unreleased changelog.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ConventionFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'UserTextLanguageRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'UserTextScriptRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'CSharpCodeView.psm1')
Import-Module (Join-Path $PSScriptRoot 'LanguageFile.psm1')
Import-Module (Join-Path $PSScriptRoot 'PathGlob.psm1')
Import-Module (Join-Path $PSScriptRoot 'CommentSemicolonRule.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckLineKind.psm1')
Import-Module (Join-Path $PSScriptRoot 'MarkdownProse.psm1')

# The type arguments of a name and the parameters of a method, which can hold a pair of their own, such as <List<int>> and ((int, int) a)
$script:TypeArgument = '<(?>[^<>]+|<[^<>]*>)*>'
$script:ParameterList = '\((?>[^()]+|\([^()]*\))*\)'
$script:ExceptionStart = [regex]::new("\bnew\s+(?:[\w.]+\.)?\w*Exception\s*(?:$script:TypeArgument)?\s*\(")
# The same without the name of the type, which the declaration in front or the throw gives
$script:TargetTyped = [regex]::new(
    "(?:\b\w*Exception(?:\s*$script:TypeArgument)?\??\s+\w+\s*(?:\{[^{}]*\}\s*=|" +
    "(?:$script:TypeArgument\s*)?$script:ParameterList\s*=>|=>?)|\bthrow)\s*new\s*\(")
# The message that an exception class passes on to its base type, by a primary constructor or by a constructor initialiser
$script:PrimaryBase = [regex]::new(
    '\bclass\s+\w*Exception\b[^{;]*?:\s*(?:[\w.]+\.)?\w*Exception\s*(?:' + $script:TypeArgument + ')?\s*\(')
$script:ClassName = [regex]::new('\bclass\s+(?!where\b)(?<name>\w+)')
$script:Initializer = [regex]::new(':\s*(?:base|this)\s*\(')
$script:LoggerMessageStart = [regex]::new('\[LoggerMessage\s*\(')
$script:DescriptorStart = [regex]::new('\bDiagnosticDescriptor\s+\w+\s*=\s*new\s*(?:DiagnosticDescriptor)?\s*\(')
# A heading of the changelog, and the word that marks the version that is not released yet: [Unreleased], Unreleased or 1.2.0 (Unreleased)
$script:Heading = [regex]::new('^(?<level>#{1,6})\s')
$script:Unreleased = [regex]::new('\bunreleased\b', 'IgnoreCase, CultureInvariant')
$script:ConstantDeclaration = [regex]::new('\bconst\s+string\s+(?<name>\w+)\s*=\s*(?<value>(?:\$@|@\$?|\$*)")')

function Add-TokenFinding
{
    <#
    .SYNOPSIS
    Adds a finding on the line of the first semicolon of a string literal, if it has one.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$Found,

        [Parameter(Mandatory)]
        [int[]]$LineStart,

        [Parameter(Mandatory)]
        [string]$Token,

        [Parameter(Mandatory)]
        [int]$Offset,

        [Parameter(Mandatory)]
        [string]$What
    )

    $semicolon = @(Get-SemicolonOffset -Token $Token)
    if ($semicolon.Count -eq 0)
    {
        return
    }

    $line = Get-LineNumber -LineStart $LineStart -Offset ($Offset + $semicolon[0])
    $Found.Add((New-ConventionFinding -LineNumber $line -Rule 'user-text-semicolon' -Message "A semicolon in ${What}: write two sentences, or use a comma or a colon."))
}

function Get-StringBetween
{
    <#
    .SYNOPSIS
    The string literals that start in the range from Start to End.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$View,

        [Parameter(Mandatory)]
        [int]$Start,

        [Parameter(Mandatory)]
        [int]$End
    )

    return @($View.Strings.GetEnumerator() | Where-Object { $_.Key -ge $Start -and $_.Key -lt $End })
}

function Get-CallEnd
{
    <#
    .SYNOPSIS
    The offset of the parenthesis that closes the one before OpenEnd, in a text whose strings and comments are blanked out.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Text,

        [Parameter(Mandatory)]
        [int]$OpenEnd
    )

    $depth = 1
    for ($i = $OpenEnd; $i -lt $Text.Length; $i++)
    {
        if ($Text[$i] -eq '(')
        {
            $depth++
        }
        elseif ($Text[$i] -eq ')')
        {
            $depth--
            if ($depth -eq 0)
            {
                return $i
            }
        }
    }

    return $Text.Length
}

function Get-ExceptionCallOpen
{
    <#
    .SYNOPSIS
    The offsets after the opening parenthesis of every call that gives an exception its message.
    #>
    [OutputType([int[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Code
    )

    foreach ($match in @($script:ExceptionStart.Matches($Code)) + @($script:TargetTyped.Matches($Code)) +
        @($script:PrimaryBase.Matches($Code)))
    {
        $match.Index + $match.Length
    }

    $classes = $script:ClassName.Matches($Code)
    foreach ($match in $script:Initializer.Matches($Code))
    {
        $owner = $classes | Where-Object { $_.Index -lt $match.Index } | Select-Object -Last 1
        if ($owner -and $owner.Groups['name'].Value -cmatch 'Exception\z')
        {
            $match.Index + $match.Length
        }
    }
}

function Find-CSharpUserTextFinding
{
    <#
    .SYNOPSIS
    The semicolons in exception messages, [LoggerMessage] messages and, in the analysers, the strings and constants of a DiagnosticDescriptor.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [switch]$Analyzer
    )

    $text = $Lines -join "`n"
    $view = Get-CodeView -Text $text
    $code = $view.Text
    [int[]]$lineStart = @(Get-LineStart -Lines $Lines)
    $found = [System.Collections.Generic.List[object]]::new()

    # Every string of the call is read, because the message can follow other arguments. A string of two calls, as of a nested exception, counts once
    $message = [System.Collections.Generic.SortedDictionary[int, string]]::new()
    foreach ($open in Get-ExceptionCallOpen -Code $code)
    {
        $end = Get-CallEnd -Text $code -OpenEnd $open
        foreach ($token in Get-StringBetween -View $view -Start $open -End $end)
        {
            $message[$token.Key] = $token.Value
        }
    }
    foreach ($offset in $message.Keys)
    {
        Add-TokenFinding -Found $found -LineStart $lineStart -Token $message[$offset] -Offset $offset -What 'the message of an exception'
    }

    # The message is the third positional argument or the named Message, and every string of the attribute is read
    foreach ($match in $script:LoggerMessageStart.Matches($code))
    {
        $open = $match.Index + $match.Length
        $end = Get-CallEnd -Text $code -OpenEnd $open
        foreach ($token in Get-StringBetween -View $view -Start $open -End $end)
        {
            Add-TokenFinding -Found $found -LineStart $lineStart -Token $token.Value -Offset $token.Key -What 'a log message'
        }
    }

    if ($Analyzer)
    {
        # C# tells names apart by their capital letters
        $constant = [System.Collections.Generic.Dictionary[string, int]]::new([System.StringComparer]::Ordinal)
        foreach ($match in $script:ConstantDeclaration.Matches($code))
        {
            $constant[$match.Groups['name'].Value] = $match.Groups['value'].Index
        }

        foreach ($match in $script:DescriptorStart.Matches($code))
        {
            $open = $match.Index + $match.Length
            $end = Get-CallEnd -Text $code -OpenEnd $open
            foreach ($token in Get-StringBetween -View $view -Start $open -End $end)
            {
                Add-TokenFinding -Found $found -LineStart $lineStart -Token $token.Value -Offset $token.Key -What 'a diagnostic text of an analyser'
            }
            $region = $code.Substring($open, $end - $open)
            foreach ($name in $constant.Keys)
            {
                if ($region -cmatch "(?<![\w.])$([regex]::Escape($name))(?!\w)")
                {
                    $offset = $constant[$name]
                    if (-not $view.Strings.ContainsKey($offset))
                    {
                        continue
                    }
                    $diagnostic = @{
                        Found = $found
                        LineStart = $lineStart
                        Token = $view.Strings[$offset]
                        Offset = $offset
                        What = 'a diagnostic text of an analyser'
                    }
                    Add-TokenFinding @diagnostic
                }
            }
        }
    }

    return $found.ToArray()
}

function Find-ChangelogUserTextFinding
{
    <#
    .SYNOPSIS
    The semicolons in the unreleased section of CHANGELOG.md, outside its code blocks.
    .DESCRIPTION
    The section starts with a heading of any level that holds the word Unreleased, and ends with the next heading of the same or a higher level.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    if ($Lines.Count -eq 0)
    {
        return @()
    }

    $found = [System.Collections.Generic.List[object]]::new()
    $kind = (Get-DocsCheckLineKind -Lines $Lines).Kind
    # The level of the heading that opened the unreleased section, or 0 outside of it
    $section = 0
    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        # A code block holds code, and a line such as "## " in it is no heading
        if ($kind[$n] -ceq 'fence')
        {
            continue
        }
        $heading = $script:Heading.Match($Lines[$n])
        if ($heading.Success)
        {
            $level = $heading.Groups['level'].Length
            if ($section -eq 0 -or $level -le $section)
            {
                $section = if ($script:Unreleased.IsMatch($Lines[$n])) { $level } else { 0 }
                continue
            }
        }
        # A semicolon in a code span or an entity is no punctuation of the text
        if ($section -gt 0 -and (Clear-CommentException -Comment (Hide-MarkdownCode -Line $Lines[$n])).Contains(';'))
        {
            $found.Add((New-ConventionFinding -LineNumber ($n + 1) -Rule 'user-text-semicolon' -Message 'A semicolon in the unreleased changelog: write two sentences, or use a comma or a colon.'))
        }
    }

    return $found.ToArray()
}

function Find-UserTextSemicolonFinding
{
    <#
    .SYNOPSIS
    The semicolons in the user-facing text of one file, chosen by its path: C# files, the messages of the scripts, the English language files and the CHANGELOG.md of the root.
    .DESCRIPTION
    Diagnostics is the matcher of New-PathGlobMatcher for the analyser sources, in which the strings of a DiagnosticDescriptor count, and VerbatimName the result of Get-SourceVerbatimName.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, which is empty, Line, Rule, Message and AlsoLine, the line of the entry in a .resw or .resx file and otherwise 0.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$RelativePath,

        [AllowEmptyCollection()]
        [regex[]]$Diagnostics = @(),

        [AllowEmptyCollection()]
        [string[]]$VerbatimName = @()
    )

    if ($RelativePath -eq 'CHANGELOG.md')
    {
        return Find-ChangelogUserTextFinding -Lines $Lines
    }
    if ($RelativePath -cmatch '\.cs\z')
    {
        $analyzer = Test-PathGlob -Matcher $Diagnostics -Path $RelativePath
        return Find-CSharpUserTextFinding -Lines $Lines -Analyzer:$analyzer
    }
    if (Test-LanguageFile -RelativePath $RelativePath)
    {
        $extension = [System.IO.Path]::GetExtension($RelativePath)
        return Find-LanguageUserTextFinding -Lines $Lines -Extension $extension -VerbatimName $VerbatimName
    }

    return Find-ScriptUserTextFinding -Lines $Lines -RelativePath $RelativePath
}

Export-ModuleMember -Function Find-UserTextSemicolonFinding
