# The rules of our own for a shell script, which read the syntax tree that shfmt writes: no echo, and no line of code with more than 120 characters.
# A test, which is a file below a folder tests, has no limit for its lines: it holds many long texts and names, and breaking them makes no test clearer.
# scripts/Test-Shell.ps1 runs them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'ProcessRunner.psm1')

$script:LineLimit = 120
$script:EchoMessage = 'Use printf with the format in single quotes instead of echo, which reads some texts as options and backslashes in its own way.'
$script:LineMessage = 'Break the line before an operator or with a backslash, so that no code stands behind column 120. A comment, a here-document and one longer text, path or address stay whole.'

# What may stand behind a long word on its line, beside redirections: closing signs, the end of a statement, an operator or a backslash that ends the line
$script:LineEnd = '^(?:[\s)}"''`]|\]\]|;;&|;;|;&|;|then(?![A-Za-z0-9_])|do(?![A-Za-z0-9_]))*(?:(?:\|\||&&|\|)\s*)?\\?\s*\z'

function Get-ShellNode
{
    <#
    .SYNOPSIS
    The nodes of a syntax tree that the rules read, by their kind.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Tree
    )

    $found = [pscustomobject]@{
        Command = [System.Collections.Generic.List[object]]::new()
        Comment = [System.Collections.Generic.List[object]]::new()
        HereDocument = [System.Collections.Generic.List[object]]::new()
        Redirection = [System.Collections.Generic.List[object]]::new()
        Substitution = [System.Collections.Generic.List[object]]::new()
        Text = [System.Collections.Generic.List[object]]::new()
        Word = [System.Collections.Generic.List[object]]::new()
    }
    # A stack, because a call for each of the many nodes of a tree is slow. It holds only nodes, and no list.
    $open = [System.Collections.Generic.Stack[System.Collections.IDictionary]]::new()
    $open.Push($Tree)
    while ($open.Count -gt 0)
    {
        $node = $open.Pop()
        if ($node.Contains('Hash')) { $found.Comment.Add($node) }
        if ($node.Contains('Hdoc')) { $found.HereDocument.Add($node['Hdoc']) }
        if ($node.Contains('Redirs')) { $found.Redirection.AddRange([object[]]$node['Redirs']) }
        $type = $node['Type']
        switch -CaseSensitive ($type)
        {
            'CallExpr' { if ($node.Contains('Args')) { $found.Command.Add($node) } }
            'CmdSubst' { $found.Substitution.Add($node) }
            'ProcSubst' { $found.Substitution.Add($node) }
            'DblQuoted' { $found.Text.Add($node) }
            'SglQuoted' { $found.Text.Add($node) }
            'Lit' { $found.Text.Add($node) }
        }
        # A word has parts without a type, or with the type Word where the tree allows several kinds
        if ($node.Contains('Parts') -and ($null -eq $type -or $type -ceq 'Word')) { $found.Word.Add($node) }

        foreach ($value in $node.Values)
        {
            if ($value -is [System.Collections.IDictionary])
            {
                # A position has nothing below it
                if (-not $value.Contains('Offset')) { $open.Push($value) }
            }
            elseif ($value -is [object[]])
            {
                foreach ($item in $value) { $open.Push($item) }
            }
        }
    }

    return $found
}

function Get-ShellWordValue
{
    <#
    .SYNOPSIS
    The text that a word stands for, or $null where the shell fills something in.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$ShellWord
    )

    $value = ''
    foreach ($part in $ShellWord['Parts'])
    {
        switch -CaseSensitive ($part['Type'])
        {
            # A backslash in front of a character of a bare word only takes its meaning away
            'Lit' { $value += $part['Value'] -replace '\\(.)', '$1' }
            'SglQuoted' { $value += $part['Value'] }
            'DblQuoted'
            {
                foreach ($inner in $part['Parts'])
                {
                    if ($inner['Type'] -cne 'Lit') { return $null }
                    $value += $inner['Value']
                }
            }
            default { return $null }
        }
    }

    return $value
}

function Find-EchoFinding
{
    <#
    .SYNOPSIS
    The commands that run echo, also behind command and builtin.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Syntax
    )

    foreach ($command in $Syntax.Command)
    {
        $words = @($command['Args'])
        $index = 0
        while ($index -lt $words.Count)
        {
            $name = Get-ShellWordValue -ShellWord $words[$index]
            if ($name -cne 'command' -and $name -cne 'builtin')
            {
                if ($name -ceq 'echo')
                {
                    $line = [int]$words[$index]['Pos']['Line']
                    [pscustomobject]@{ Line = $line; Rule = 'avoid-echo'; Message = $script:EchoMessage }
                }
                break
            }

            $index++
            while ($index -lt $words.Count)
            {
                $option = Get-ShellWordValue -ShellWord $words[$index]
                if ($option -cnotmatch '^-') { break }
                # command -v and command -V only say what a name stands for, and run nothing
                if ($option -cmatch '^-[A-Za-z]*[vV]')
                {
                    $index = $words.Count
                    break
                }
                $index++
                if ($option -ceq '--') { break }
            }
        }
    }
}

function Get-ShellNodeByLine
{
    <#
    .SYNOPSIS
    The nodes that touch each of the lines, by the number of the line.
    #>
    [OutputType([hashtable])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]]$Nodes = @(),

        [Parameter(Mandatory)]
        [hashtable]$LongLine
    )

    $table = @{}
    foreach ($number in $LongLine.Keys)
    {
        $table[$number] = [System.Collections.Generic.List[object]]::new()
    }
    foreach ($item in $Nodes)
    {
        # A redirection ends with its word, while its End also covers the body of a here-document
        $last = if ($item.Contains('Word')) { $item['Word']['End']['Line'] } else { $item['End']['Line'] }
        for ($number = [int]$item['Pos']['Line']; $number -le $last; $number++)
        {
            if ($table.ContainsKey($number)) { $table[$number].Add($item) }
        }
    }

    return $table
}

function Test-ShellNodeAt
{
    <#
    .SYNOPSIS
    True when the node covers the byte at the offset.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$SyntaxNode,

        [Parameter(Mandatory)]
        [int]$Offset
    )

    return $SyntaxNode['Pos']['Offset'] -le $Offset -and $Offset -lt $SyntaxNode['End']['Offset']
}

function Test-ShellLineEnd
{
    <#
    .SYNOPSIS
    True when nothing but redirections, closing signs and the end of the statement follows the word on its line.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Syntax,

        [Parameter(Mandatory)]
        [byte[]]$Byte,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$ShellWord,

        [Parameter(Mandatory)]
        [int]$LineEndOffset
    )

    $from = [int]$ShellWord['End']['Offset']
    $length = $LineEndOffset - $from
    if ($length -le 0) { return $true }

    $rest = [byte[]]::new($length)
    [System.Array]::Copy($Byte, $from, $rest, 0, $length)
    $covered = [System.Collections.Generic.List[object]]::new()
    foreach ($redirection in $Syntax.Redirection)
    {
        # A here-document redirection also covers its body, which the word behind the operator does not
        $start = [int]$redirection['Pos']['Offset']
        $end = [int]$redirection['Word']['End']['Offset']
        if ($end -le $from -or $start -ge $LineEndOffset) { continue }
        $covered.Add(@($start, $end))
        for ($index = [math]::Max($start, $from); $index -lt [math]::Min($end, $LineEndOffset); $index++)
        {
            $rest[$index - $from] = 32
        }
    }
    # Another word behind it is no closing sign, although it can look like one, such as then or ""
    foreach ($other in $Syntax.Word)
    {
        $start = [int]$other['Pos']['Offset']
        if ($start -lt $from -or $start -ge $LineEndOffset) { continue }
        if (@($covered | Where-Object { $_[0] -le $start -and $start -lt $_[1] }).Count -eq 0) { return $false }
    }

    return [System.Text.Encoding]::UTF8.GetString($rest) -cmatch $script:LineEnd
}

function Test-ShellSubstitution
{
    <#
    .SYNOPSIS
    True when a word or a text holds a command substitution, at the offset or anywhere in it.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        # The command substitutions by the line on which they start
        [Parameter(Mandatory)]
        [System.Collections.Generic.Dictionary[int, System.Collections.Generic.List[object]]]$Substitution,

        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$SyntaxNode,

        [int]$Offset = -1
    )

    $list = $null
    for ($number = [int]$SyntaxNode['Pos']['Line']; $number -le $SyntaxNode['End']['Line']; $number++)
    {
        if (-not $Substitution.TryGetValue($number, [ref]$list)) { continue }
        foreach ($inner in $list)
        {
            if ($inner['Pos']['Offset'] -lt $SyntaxNode['Pos']['Offset'] -or
                $inner['End']['Offset'] -gt $SyntaxNode['End']['Offset'])
            {
                continue
            }
            if ($Offset -lt 0 -or (Test-ShellNodeAt -SyntaxNode $inner -Offset $Offset))
            {
                return $true
            }
        }
    }

    return $false
}

function Test-ShellLongLine
{
    <#
    .SYNOPSIS
    True when a line with more than 120 characters has no code behind column 120 that a break could move.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        # The nodes that touch the line
        [Parameter(Mandatory)]
        [pscustomobject]$Syntax,

        [Parameter(Mandatory)]
        [byte[]]$Byte,

        [Parameter(Mandatory)]
        [int]$LineNumber,

        # The byte offset of the first character behind the limit
        [Parameter(Mandatory)]
        [int]$Offset,

        [Parameter(Mandatory)]
        [int]$LineEndOffset
    )

    foreach ($whole in $Syntax.Whole)
    {
        if (Test-ShellNodeAt -SyntaxNode $whole -Offset $Offset) { return $true }
    }

    # A line in the middle of a text over several lines is inside that text
    foreach ($text in $Syntax.Text)
    {
        if ($text['Pos']['Line'] -lt $LineNumber -and $LineNumber -lt $text['End']['Line'] -and
            (Test-ShellNodeAt -SyntaxNode $text -Offset $Offset) -and
            -not (Test-ShellSubstitution -Substitution $Syntax.Substitution -SyntaxNode $text -Offset $Offset))
        {
            return $true
        }
    }

    foreach ($word in $Syntax.Word)
    {
        # The word starts at the limit or in front of it and goes on behind it
        if ($word['Pos']['Offset'] -ge $Offset -or $word['End']['Offset'] -le $Offset) { continue }
        # A word with a command substitution is code, so its inner words count one by one
        if (Test-ShellSubstitution -Substitution $Syntax.Substitution -SyntaxNode $word) { continue }
        if ($word['End']['Line'] -gt $LineNumber -or
            (Test-ShellLineEnd -Syntax $Syntax -Byte $Byte -ShellWord $word -LineEndOffset $LineEndOffset))
        {
            return $true
        }
    }

    return $false
}

function Find-ShortLineFinding
{
    <#
    .SYNOPSIS
    The lines with code behind column 120.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Syntax,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ScriptText
    )

    # The positions of the tree count the bytes of UTF-8, and the limit counts characters
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($ScriptText)
    $long = @{}
    $start = 0
    $line = 0
    while ($start -lt $bytes.Length)
    {
        $line++
        $end = [System.Array]::IndexOf($bytes, [byte]10, $start)
        if ($end -lt 0) { $end = $bytes.Length }
        $next = $end + 1
        if ($end -gt $start -and $bytes[$end - 1] -eq 13) { $end-- }

        # A character has at least one byte
        if ($end - $start -gt $script:LineLimit)
        {
            $offset = $start
            $count = 0
            foreach ($character in [System.Text.Encoding]::UTF8.GetString($bytes, $start, $end - $start).EnumerateRunes())
            {
                if ($count -eq $script:LineLimit)
                {
                    $long[$line] = [pscustomobject]@{ Offset = $offset; End = $end }
                    break
                }
                $count++
                $offset += $character.Utf8SequenceLength
            }
        }
        $start = $next
    }
    if ($long.Count -eq 0) { return }

    # Sorted by line once, because a search through all nodes for each long line takes long in a long script
    $whole = Get-ShellNodeByLine -Nodes (@($Syntax.Comment) + @($Syntax.HereDocument)) -LongLine $long
    $redirections = Get-ShellNodeByLine -Nodes $Syntax.Redirection -LongLine $long
    $texts = Get-ShellNodeByLine -Nodes $Syntax.Text -LongLine $long
    $words = Get-ShellNodeByLine -Nodes $Syntax.Word -LongLine $long
    $substitutions = [System.Collections.Generic.Dictionary[int, System.Collections.Generic.List[object]]]::new()
    foreach ($substitution in $Syntax.Substitution)
    {
        $first = [int]$substitution['Pos']['Line']
        if (-not $substitutions.ContainsKey($first))
        {
            $substitutions[$first] = [System.Collections.Generic.List[object]]::new()
        }
        $substitutions[$first].Add($substitution)
    }

    foreach ($number in $long.Keys | Sort-Object)
    {
        $onLine = [pscustomobject]@{
            Whole = $whole[$number]
            Redirection = $redirections[$number]
            Substitution = $substitutions
            Text = $texts[$number]
            Word = $words[$number]
        }
        $place = @{
            Syntax = $onLine
            Byte = $bytes
            LineNumber = $number
            Offset = $long[$number].Offset
            LineEndOffset = $long[$number].End
        }
        if (-not (Test-ShellLongLine @place))
        {
            [pscustomobject]@{ Line = $number; Rule = 'short-line'; Message = $script:LineMessage }
        }
    }
}

function Find-ShellScriptFinding
{
    <#
    .SYNOPSIS
    The breaches of our own rules in one shell script, in the order of its lines.
    .DESCRIPTION
    A script below a folder tests has no limit for its lines.
    Throws when shfmt cannot read the script.
    .PARAMETER Path
    The path of the script from the root of the repository, with / between the folders.
    shfmt takes the dialect from the name, together with the first line.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Line, Rule, which is avoid-echo or short-line, and Message.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Shfmt,

        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ScriptText
    )

    $run = Invoke-Process -FilePath $Shfmt -ArgumentList @('--to-json', '--filename', $Path) -InputText $ScriptText
    if ($run.ExitCode -ne 0) { throw "shfmt cannot read ${Path}: $($run.Error.Trim())" }
    $syntax = Get-ShellNode -Tree (ConvertFrom-Json -InputObject $run.Output -AsHashtable -Depth 1024)

    $findings = @(
        Find-EchoFinding -Syntax $syntax
        if ($Path -cnotmatch '(^|/)tests/')
        {
            Find-ShortLineFinding -Syntax $syntax -ScriptText $ScriptText
        }
    )

    return $findings | Sort-Object -Property Line, Rule -Culture 'en-US'
}

Export-ModuleMember -Function Find-ShellScriptFinding
