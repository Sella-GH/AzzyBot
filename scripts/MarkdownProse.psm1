# The Markdown scanning that the documentation check, the conventions check and the checks of the pull request text share: the fenced code, the lines of prose, the inline code and the link definitions.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# No backtick follows an opening run of backticks, or the run starts a code span
$script:Fence = [regex]::new('^ {0,3}(`{3,}(?!.*`)|~{3,})', 'CultureInvariant')
$script:LineEnd = [regex]::new('\r\n|\r|\n')
$script:CodeSpan = [regex]::new('(?<!`)(`+)(?!`)[\s\S]*?(?<!`)\1(?!`)', 'CultureInvariant')
# A link definition from its label on: a footnote and prose after a label in brackets are none, because only a title may follow the target. A title can end on a later line
$script:Definition = '\[(?!\^)[^\]]+\]:\s*(<[^>]*>|\S+)(?=(?:\s+(?:"(?:\\.|[^"\\])*"?|''(?:\\.|[^''\\])*''?|\((?:\\.|[^()\\])*\)?))?\s*$)'
$script:BlankSpan = [System.Text.RegularExpressions.MatchEvaluator] { param($match) [string]::new(' ', $match.Length) }

function Get-MarkdownCodeSpanPattern
{
    <#
    .SYNOPSIS
    The pattern of an inline code span, for an expression that must tell one from the text around it.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    return "$script:CodeSpan"
}

function Get-MarkdownDefinitionPattern
{
    <#
    .SYNOPSIS
    The pattern of a link definition from its label on, whose first group is the target, so that the link rules and the sentences rule agree on it.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    return $script:Definition
}

function Hide-MarkdownCode
{
    <#
    .SYNOPSIS
    Blanks out the inline code spans of a line and keeps its length.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    if ($Line.IndexOf('`', [System.StringComparison]::Ordinal) -lt 0)
    {
        return $Line
    }

    return $script:CodeSpan.Replace($Line, $script:BlankSpan)
}

function New-MarkdownFence
{
    <#
    .SYNOPSIS
    A scanner of the fenced code of a Markdown text, outside a fence, for Step-MarkdownFence.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Marker, the run of characters that opened the fence, or $null outside one.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param()

    return [pscustomobject]@{ Marker = $null }
}

function Step-MarkdownFence
{
    <#
    .SYNOPSIS
    Reads the next line of a text into the scanner and says whether the line belongs to a fence, its opening and closing lines included.
    .DESCRIPTION
    A fence opens with three or more backticks or tildes after at most three spaces.
    It closes only with a line of its own character, at least as long and with nothing after it.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Fence,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    $match = $script:Fence.Match($Line)
    if ($null -eq $Fence.Marker)
    {
        if (-not $match.Success)
        {
            return $false
        }
        $Fence.Marker = $match.Groups[1].Value
        return $true
    }

    $run = $match.Groups[1].Value
    if ($match.Success -and $run[0] -ceq $Fence.Marker[0] -and $run.Length -ge $Fence.Marker.Length -and
        $Line.Trim() -ceq $run)
    {
        $Fence.Marker = $null
    }
    return $true
}

function Get-MarkdownProseLine
{
    <#
    .SYNOPSIS
    The lines of a Markdown text that are prose.
    .DESCRIPTION
    CRLF, CR and LF end a line, and $null is a text of one empty line.
    Fenced code is left out unless KeepFence is set.
    CutComment cuts HTML comments out, also across lines, and Text is then what is left of the line.
    The marker of a comment inside inline code starts none.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Number, counted from 1, and Text.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text,

        [switch]$KeepFence,

        [switch]$CutComment
    )

    $fence = New-MarkdownFence
    $inComment = $false
    $all = $script:LineEnd.Split("$Text")
    for ($i = 0; $i -lt $all.Count; $i++)
    {
        $line = $all[$i]
        if ($null -ne $fence.Marker)
        {
            $null = Step-MarkdownFence -Fence $fence -Line $line
            continue
        }

        $visible = $line
        if ($CutComment)
        {
            $visible = ''
            $rest = $line
            while ($true)
            {
                $edge = if ($inComment) { $rest.IndexOf('-->', [System.StringComparison]::Ordinal) }
                else { (Hide-MarkdownCode $rest).IndexOf('<!--', [System.StringComparison]::Ordinal) }
                if ($edge -lt 0)
                {
                    if (-not $inComment)
                    {
                        $visible += $rest
                    }
                    break
                }
                if (-not $inComment)
                {
                    $visible += $rest.Substring(0, $edge)
                }
                # The dashes of the opening may be those of the closing, because <!--> is a whole comment
                $rest = $rest.Substring($edge + $(if ($inComment) { 3 } else { 2 }))
                $inComment = -not $inComment
            }
        }

        if (-not $KeepFence -and (Step-MarkdownFence -Fence $fence -Line $visible))
        {
            continue
        }
        [pscustomobject]@{ Number = $i + 1; Text = $visible }
    }
}

Export-ModuleMember -Function New-MarkdownFence, Step-MarkdownFence, Get-MarkdownProseLine,
Get-MarkdownCodeSpanPattern, Get-MarkdownDefinitionPattern, Hide-MarkdownCode
