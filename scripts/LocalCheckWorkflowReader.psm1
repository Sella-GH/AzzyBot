# A reader of the block-style YAML of workflows and actions, so that no rule of the workflow form reads YAML itself.
# It reads what such a file holds and nothing more, and it names the lines that it cannot read.
# Text inside a block scalar or a quoted text is never read as a key.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:KeyLine = [regex]::new(
    '^(?<anchor>&\S+\s+)?(?:"(?<double>(?:[^"\\]|\\.)*)"|''(?<single>(?:[^'']|'''')*)''|' +
    '(?<plain>(?![\[\{"''#&*|>])(?:(?!\s#|:(?:\s|\z)).)+?))[ \t]*:(?=\s|\z)\s*(?<rest>.*)\z',
    'CultureInvariant')
$script:Dash = [regex]::new('^-(?:\s+|\z)', 'CultureInvariant')
$script:BlockHeader = [regex]::new('^[|>][+\-0-9]*\s*(?:#\s*(?<comment>.*?))?\s*\z', 'CultureInvariant')
$script:Comment = [regex]::new('(?:^|\s)#\s*(?<comment>.*?)\s*\z', 'CultureInvariant')
$script:DoubleQuoted = [regex]::new('^"(?<body>(?:[^"\\]|\\.)*)"(?<after>.*)\z', 'CultureInvariant, Singleline')
# The first of two quotes never closes, also where the value goes on in the next line
$script:SingleQuoted = [regex]::new('^''(?<body>(?:[^'']|'''')*)''(?!'')(?<after>.*)\z', 'CultureInvariant, Singleline')
# The parts of a collection in braces or brackets. A colon separates only where a space, a bracket or a quoted key is beside it.
$script:FlowToken = [regex]::new(
    '\G(?:(?<space>\s+|#[^\n]*)|(?<punct>[\[\]{},]|:(?=[\s,\[\]{}]|\z)|(?<=["''\]}]):)|' +
    '"(?<double>(?:[^"\\]|\\.)*)"|''(?<single>(?:[^'']|'''')*)''|' +
    '(?<plain>(?:\$\{\{.*?\}\}|:(?![\s,\[\]{}]|\z)|(?<!\s)#|[^\[\]{},:#\s]|[ \t]+(?![\s#]|:(?:\s|\z)))+))',
    'CultureInvariant, Singleline')

function Add-WorkflowEntry
{
    <#
    .SYNOPSIS
    Adds an entry to a document under its parent and returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [AllowNull()]
        [pscustomobject]$Parent,

        [AllowEmptyString()]
        [string]$Key = '',

        [Parameter(Mandatory)]
        [int]$Index,

        [int]$Indent = 0,

        [switch]$Item,

        [switch]$InFlow
    )

    $parentPath = if ($Parent) { $Parent.Path } else { '' }
    $children = $null
    if (-not $Document.Child.TryGetValue($parentPath, [ref]$children))
    {
        $children = [System.Collections.Generic.List[pscustomobject]]::new()
        $Document.Child[$parentPath] = $children
    }
    $name = if ($Item) { "$($children.Count)" } else { $Key }
    $entry = [pscustomobject]@{
        Index = $Index
        Indent = $Indent
        Path = if ($parentPath) { "$parentPath/$name" } else { $name }
        Parent = $parentPath
        Key = $name
        Value = ''
        Kind = 'Map'
        Text = [object[]]@()
        IsItem = [bool]$Item
        InFlow = [bool]$InFlow
        Anchor = $false
    }
    $children.Add($entry)
    $Document.ByPath[$entry.Path] = $entry
    $Document.Entry.Add($entry)

    return $entry
}

function Add-WorkflowScalar
{
    <#
    .SYNOPSIS
    Gives an entry a value of one or several lines.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$TextLine,

        [ValidateSet('Scalar', 'Block')]
        [string]$Kind = 'Scalar'
    )

    $WorkflowEntry.Kind = $Kind
    $WorkflowEntry.Text = $TextLine
    $WorkflowEntry.Value = @(foreach ($part in $TextLine) { $part.Text }) -join ($Kind -ceq 'Block' ? "`n" : ' ')
}

function Read-WorkflowBlock
{
    <#
    .SYNOPSIS
    Reads the lines of a block scalar into an entry and returns the index of the first line after it.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        [Parameter(Mandatory)]
        [int]$Index,

        [Parameter(Mandatory)]
        [int]$Indent
    )

    $text = [System.Collections.Generic.List[object]]::new()
    $contentIndent = -1
    for ($i = $Index + 1; $i -lt $Document.Lines.Count; $i++)
    {
        $line = $Document.Lines[$i]
        if (-not $line.Trim())
        {
            $text.Add([pscustomobject]@{ Index = $i; Text = '' })
            continue
        }
        $depth = $line.Length - $line.TrimStart(' ').Length
        if ($depth -le $Indent -or ($contentIndent -ge 0 -and $depth -lt $contentIndent))
        {
            break
        }
        if ($contentIndent -lt 0)
        {
            $contentIndent = $depth
        }
        $text.Add([pscustomobject]@{ Index = $i; Text = $line.Substring($contentIndent) })
    }
    while ($text.Count -gt 0 -and -not $text[$text.Count - 1].Text)
    {
        $text.RemoveAt($text.Count - 1)
    }
    Add-WorkflowScalar -WorkflowEntry $WorkflowEntry -TextLine $text.ToArray() -Kind Block

    return $i
}

function Read-WorkflowQuoted
{
    <#
    .SYNOPSIS
    Reads a quoted value, which may go on in further lines, and returns the index of the first line after it.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        [Parameter(Mandatory)]
        [string]$Source,

        [Parameter(Mandatory)]
        [int]$Index
    )

    $double = $Source[0] -eq '"'
    $pattern = $double ? $script:DoubleQuoted : $script:SingleQuoted
    $buffer = $Source
    $last = $Index
    $found = $pattern.Match($buffer)
    while (-not $found.Success -and $last + 1 -lt $Document.Lines.Count)
    {
        $last++
        $buffer += "`n" + $Document.Lines[$last].Trim()
        $found = $pattern.Match($buffer)
    }
    if (-not $found.Success)
    {
        $Document.Unread.Add($Index)
        return $Index + 1
    }
    $body = $found.Groups['body'].Value
    $body = $double ? ($body -replace '\\(["\\/])', '$1') : $body.Replace("''", "'")
    $comment = $script:Comment.Match($found.Groups['after'].Value)
    if ($comment.Success)
    {
        $Document.Comment[$last] = $comment.Groups['comment'].Value
    }
    $number = $Index
    $text = @(foreach ($line in $body.Split("`n")) { [pscustomobject]@{ Index = $number++; Text = $line } })
    Add-WorkflowScalar -WorkflowEntry $WorkflowEntry -TextLine $text

    return $last + 1
}

function Read-WorkflowPlain
{
    <#
    .SYNOPSIS
    Reads a value without quotes, which goes on in each following line that is indented further, and returns the index of the first line after it.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        [Parameter(Mandatory)]
        [string]$Source,

        [Parameter(Mandatory)]
        [int]$Index,

        [Parameter(Mandatory)]
        [int]$Indent
    )

    $text = [System.Collections.Generic.List[object]]::new()
    $part = $Source
    $next = $Index + 1
    for ($i = $Index; $i -lt $Document.Lines.Count; $i++)
    {
        if ($i -gt $Index)
        {
            $line = $Document.Lines[$i]
            $part = $line.Trim()
            if (-not $part)
            {
                continue
            }
            if ($part -cmatch '^#' -or $line.Length - $line.TrimStart().Length -le $Indent)
            {
                break
            }
        }
        $comment = $script:Comment.Match($part)
        if ($comment.Success)
        {
            $Document.Comment[$i] = $comment.Groups['comment'].Value
            $part = $part.Substring(0, $comment.Index)
        }
        $text.Add([pscustomobject]@{ Index = $i; Text = $part.TrimEnd() })
        $next = $i + 1
        # A comment ends such a value
        if ($comment.Success)
        {
            break
        }
    }
    Add-WorkflowScalar -WorkflowEntry $WorkflowEntry -TextLine $text.ToArray()

    return $next
}

function Get-FlowToken
{
    <#
    .SYNOPSIS
    The parts of a collection in braces or brackets up to the bracket that closes it, or nothing when the text does not close it.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Text
    )

    $tokens = $script:FlowToken.Matches($Text)
    $depth = 0
    $closed = $false
    foreach ($token in $tokens)
    {
        if (-not $token.Groups['punct'].Success)
        {
            continue
        }
        switch -CaseSensitive ($token.Value)
        {
            { $_ -in '{', '[' } { $depth++; break }
            { $_ -in '}', ']' }
            {
                $depth--
                $closed = $closed -or $depth -eq 0
                break
            }
        }
    }
    if ($closed)
    {
        return @($tokens)
    }
}

function Read-WorkflowFlow
{
    <#
    .SYNOPSIS
    Reads a collection in braces or brackets into the entries below an entry and returns the index of the first line after it.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        [Parameter(Mandatory)]
        [string]$Source,

        [Parameter(Mandatory)]
        [int]$Index
    )

    $buffer = $Source
    $last = $Index
    $tokens = @(Get-FlowToken -Text $buffer)
    while ($tokens.Count -eq 0 -and $last + 1 -lt $Document.Lines.Count)
    {
        $last++
        $buffer += "`n" + $Document.Lines[$last]
        $tokens = @(Get-FlowToken -Text $buffer)
    }
    if ($tokens.Count -eq 0)
    {
        $Document.Unread.Add($Index)
        return $Index + 1
    }

    $WorkflowEntry.Kind = 'Flow'
    $WorkflowEntry.Value = $buffer
    $open = [System.Collections.Generic.Stack[pscustomobject]]::new()
    $number = $Index
    $seen = 0
    $done = $false
    foreach ($token in $tokens)
    {
        $number += $buffer.Substring($seen, $token.Index - $seen).Split("`n").Count - 1
        $seen = $token.Index
        if ($token.Groups['space'].Success)
        {
            if ($token.Value -cmatch '^#')
            {
                $Document.Comment[$number] = $token.Value.TrimStart('#').Trim()
            }
            continue
        }
        # What stands behind the closing bracket belongs to no collection
        if ($done)
        {
            continue
        }
        $frame = if ($open.Count -gt 0) { $open.Peek() } else { $null }
        if ($token.Groups['punct'].Success)
        {
            switch -CaseSensitive ($token.Value)
            {
                { $_ -in '{', '[' }
                {
                    $node = if (-not $frame) { $WorkflowEntry }
                    elseif ($frame.Value) { $frame.Value }
                    else { Add-WorkflowEntry -Document $Document -Parent $frame.Node -Index $number -Item -InFlow }
                    $node.Kind = 'Flow'
                    if ($node -ne $WorkflowEntry)
                    {
                        $node.Value = $token.Value
                    }
                    $open.Push([pscustomobject]@{ Node = $node; Map = $token.Value -ceq '{'; Key = $null; Value = $null })
                    break
                }
                { $_ -in '}', ']' } { $null = $open.Pop(); break }
                ':' { $frame.Value = $frame.Key; break }
                ',' { $frame.Key = $null; $frame.Value = $null; break }
            }
            $done = $open.Count -eq 0
            continue
        }
        $scalar = if ($token.Groups['double'].Success) { $token.Groups['double'].Value -replace '\\(["\\/])', '$1' }
        elseif ($token.Groups['single'].Success) { $token.Groups['single'].Value.Replace("''", "'") }
        else { $token.Value.TrimEnd() }
        if ($frame.Value)
        {
            $part = [pscustomobject]@{ Index = $number; Text = $scalar }
            Add-WorkflowScalar -WorkflowEntry $frame.Value -TextLine @($part)
        }
        elseif ($frame.Map)
        {
            $frame.Key = Add-WorkflowEntry -Document $Document -Parent $frame.Node -Key $scalar -Index $number -InFlow
            Add-WorkflowScalar -WorkflowEntry $frame.Key -TextLine @()
        }
        else
        {
            $item = Add-WorkflowEntry -Document $Document -Parent $frame.Node -Index $number -Item -InFlow
            Add-WorkflowScalar -WorkflowEntry $item -TextLine @([pscustomobject]@{ Index = $number; Text = $scalar })
        }
    }

    return $last + 1
}

function Read-WorkflowValue
{
    <#
    .SYNOPSIS
    Reads what stands behind a key or a dash into an entry and returns the index of the next line to read.
    .DESCRIPTION
    An entry without a value keeps the kind Map, and its keys or items are the lines that follow.
    Indent is the column behind which a line still belongs to the value.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Rest,

        [Parameter(Mandatory)]
        [int]$Index,

        [Parameter(Mandatory)]
        [int]$Indent
    )

    $value = $Rest
    if ($value -cmatch '^&\S+\s*')
    {
        $WorkflowEntry.Anchor = $true
        $value = $value.Substring($Matches[0].Length)
    }
    $value = $value -replace '^!!\S+\s*', ''
    if (-not $value -or $value -cmatch '^#')
    {
        if ($value)
        {
            $Document.Comment[$Index] = $value.TrimStart('#').Trim()
        }
        return $Index + 1
    }
    $at = @{ Document = $Document; WorkflowEntry = $WorkflowEntry; Index = $Index }
    $header = $script:BlockHeader.Match($value)
    if ($header.Success)
    {
        if ($header.Groups['comment'].Success)
        {
            $Document.Comment[$Index] = $header.Groups['comment'].Value
        }
        return Read-WorkflowBlock @at -Indent $Indent
    }
    if ($value -cmatch '^[\[{]')
    {
        return Read-WorkflowFlow @at -Source $value
    }
    if ($value -cmatch '^["'']')
    {
        return Read-WorkflowQuoted @at -Source $value
    }

    return Read-WorkflowPlain @at -Source $value -Indent $Indent
}

function Read-WorkflowDocument
{
    <#
    .SYNOPSIS
    The entries of a workflow or an action.
    .DESCRIPTION
    The path of an entry names the keys above it and the number of each item, such as jobs/build/steps/2/run.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, IsWorkflow, Lines, Entry, ByPath, Child, Comment and Unread.
    Entry is the list of the entries in the order of the file, each with Index, Indent, Path, Parent, Key, Value, Kind, Text, IsItem, InFlow and Anchor.
    Kind is Map, Scalar, Block or Flow, and Text holds the lines of a value, each with Index and Text.
    Comment maps the index of a line to its comment, and Unread lists the indexes of the lines that could not be read.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $document = [pscustomobject]@{
        Path = $Path
        IsWorkflow = $Path -like '.github/workflows/*'
        Lines = $Lines
        Entry = [System.Collections.Generic.List[pscustomobject]]::new()
        ByPath = [System.Collections.Generic.Dictionary[string, pscustomobject]]::new([System.StringComparer]::Ordinal)
        Child = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
        Comment = [System.Collections.Generic.Dictionary[int, string]]::new()
        Unread = [System.Collections.Generic.List[int]]::new()
    }
    # The entries whose keys or items may follow, the innermost on top
    $open = [System.Collections.Generic.Stack[pscustomobject]]::new()
    $i = 0
    while ($i -lt $Lines.Count)
    {
        $content = $Lines[$i].TrimStart(' ')
        $column = $Lines[$i].Length - $content.Length
        if (-not $content.Trim() -or $content -cmatch '^#|^(?:---|\.\.\.)\s*(?:#.*)?\z')
        {
            $i++
            continue
        }

        $dash = $script:Dash.Match($content)
        while ($dash.Success)
        {
            # A list may stand in the column of its key, so only a deeper entry and the item before are closed
            while ($open.Count -gt 0 -and
                ($open.Peek().Indent -gt $column -or ($open.Peek().Indent -eq $column -and $open.Peek().IsItem)))
            {
                $null = $open.Pop()
            }
            $parent = if ($open.Count -gt 0) { $open.Peek() } else { $null }
            $open.Push((Add-WorkflowEntry -Document $document -Parent $parent -Index $i -Indent $column -Item))
            $column += $dash.Length
            $content = $content.Substring($dash.Length)
            $dash = $script:Dash.Match($content)
        }
        if (-not $content.Trim() -or $content -cmatch '^#')
        {
            $i++
            continue
        }

        $key = $script:KeyLine.Match($content)
        if ($key.Success)
        {
            while ($open.Count -gt 0 -and $open.Peek().Indent -ge $column)
            {
                $null = $open.Pop()
            }
            $parent = if ($open.Count -gt 0) { $open.Peek() } else { $null }
            $name = if ($key.Groups['double'].Success) { $key.Groups['double'].Value }
            elseif ($key.Groups['single'].Success) { $key.Groups['single'].Value }
            else { $key.Groups['plain'].Value }
            $entry = Add-WorkflowEntry -Document $document -Parent $parent -Key $name -Index $i -Indent $column
            $entry.Anchor = $key.Groups['anchor'].Success
            $rest = $key.Groups['rest'].Value
            $i = Read-WorkflowValue -Document $document -WorkflowEntry $entry -Rest $rest -Index $i -Indent $column
            if ($entry.Kind -ceq 'Map')
            {
                $open.Push($entry)
            }
        }
        elseif ($open.Count -gt 0 -and $open.Peek().Indent -lt $column -and $open.Peek().Kind -ceq 'Map' -and
            -not $document.Child.ContainsKey($open.Peek().Path))
        {
            # A value in the line below its key, or the text of an item
            $entry = $open.Peek()
            $at = @{ Document = $document; WorkflowEntry = $entry; Index = $i; Indent = $entry.Indent }
            $i = Read-WorkflowValue @at -Rest $content
        }
        else
        {
            $document.Unread.Add($i)
            $i++
        }
    }

    return $document
}

function Get-WorkflowEntry
{
    <#
    .SYNOPSIS
    The entry at a path of a document, or nothing.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, an entry of Read-WorkflowDocument.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $entry = $null
    if ($Document.ByPath.TryGetValue($Path, [ref]$entry))
    {
        return $entry
    }
}

function Get-WorkflowChild
{
    <#
    .SYNOPSIS
    The keys or items directly below a path of a document.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, the entries of Read-WorkflowDocument.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $children = $null
    if ($Document.Child.TryGetValue($Path, [ref]$children))
    {
        return $children.ToArray()
    }
}

function Get-WorkflowJob
{
    <#
    .SYNOPSIS
    The jobs of a workflow that are written in block style.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, the entries of Read-WorkflowDocument.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $jobs = Get-WorkflowEntry -Document $Document -Path 'jobs'
    if ($jobs -and $jobs.Kind -ceq 'Map')
    {
        Get-WorkflowChild -Document $Document -Path 'jobs' | Where-Object Kind -CEQ 'Map'
    }
}

function Test-WorkflowStepList
{
    <#
    .SYNOPSIS
    Whether the steps of a job, of an action or of a group with parallel stand at a path.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Path
    )

    return $Path -cmatch '^(?:jobs/[^/]+|runs)/steps(?:/[0-9]+/parallel)?\z'
}

function Get-WorkflowStep
{
    <#
    .SYNOPSIS
    The steps of the jobs of a workflow or of an action.
    .DESCRIPTION
    The steps of a group with parallel come behind the step that holds them.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, the entries of Read-WorkflowDocument.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    foreach ($entry in $Document.Entry)
    {
        if ($entry.IsItem -and (Test-WorkflowStepList -Path $entry.Parent))
        {
            $entry
        }
    }
}

function Get-WorkflowEvent
{
    <#
    .SYNOPSIS
    The events that start a workflow.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Name and Entry.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $on = Get-WorkflowEntry -Document $Document -Path 'on'
    if (-not $on)
    {
        return
    }
    if ($on.Kind -ceq 'Scalar')
    {
        return [pscustomobject]@{ Name = $on.Value; Entry = $on }
    }
    foreach ($child in Get-WorkflowChild -Document $Document -Path 'on')
    {
        [pscustomobject]@{ Name = $child.IsItem ? $child.Value : $child.Key; Entry = $child }
    }
}

Export-ModuleMember -Function Read-WorkflowDocument, Get-WorkflowEntry, Get-WorkflowChild, Get-WorkflowJob,
Test-WorkflowStepList, Get-WorkflowStep, Get-WorkflowEvent
