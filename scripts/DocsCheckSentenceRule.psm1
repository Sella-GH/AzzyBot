# The sentences rule of the documentation check, one sentence per line of prose, and the rewrite that applies it.
# A record (type history) stays as it was written, so its lines are neither reported nor rewritten.
# docs/000-handbook/030-documentation.md owns the rule.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'DocsCheckFiles.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckFrontMatterParser.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckMarkdown.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckSentence.psm1')
Import-Module (Join-Path $PSScriptRoot 'DocsCheckSentenceLine.psm1')

$script:WaiverForm = '<!-- docs-check: allow-sentences - <reason> -->'
$script:LineEnd = [regex]::new('(\r\n|\n)', 'CultureInvariant')

function Get-DocsCheckSentenceRead
{
    <#
    .SYNOPSIS
    What the rule reads of a document: Count, the lines with more than one sentence by index, and Read, the prose and the waivers, or $null when there is nothing to report.
    .DESCRIPTION
    The lines are classified only when a line could be reported or a waiver could be judged, so that a clean document costs little.
    A record has nothing to report.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $text = [string]::Join("`n", [string[]]$Document.Lines)
    $waived = $text.Contains('allow-sentences')
    if (-not $waived -and -not (Test-DocsCheckSentenceCandidate -Line $text))
    {
        return
    }

    $count = [System.Collections.Generic.SortedDictionary[int, int]]::new()
    for ($i = $Document.BodyStart; $i -lt $Document.Lines.Length; $i++)
    {
        if (-not (Test-DocsCheckSentenceCandidate -Line $Document.Lines[$i]))
        {
            continue
        }
        $sentences = (Split-DocsCheckSentence -Line $Document.Lines[$i]).Parts.Count
        if ($sentences -gt 1)
        {
            $count[$i] = $sentences
        }
    }
    if (($count.Count -eq 0 -and -not $waived) -or (Test-DocsCheckRecord -Document $Document))
    {
        return
    }

    return [pscustomobject]@{ Count = $count; Read = Get-DocsCheckProseLine -Document $Document }
}

function Get-DocsCheckSentenceFinding
{
    <#
    .SYNOPSIS
    The sentences findings: a line of prose with more than one sentence, a waiver without a reason and a waiver that is not needed.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Path, Line, Rule and Message.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [pscustomobject[]]$Documents
    )

    foreach ($doc in $Documents)
    {
        $sentences = Get-DocsCheckSentenceRead -Document $doc
        if ($null -eq $sentences)
        {
            continue
        }

        $read = $sentences.Read
        foreach ($i in $sentences.Count.Keys)
        {
            if ($read.Prose[$i])
            {
                New-DocsCheckFinding -Path $doc.Path -LineNumber ($i + 1) -Rule 'sentences' -Message "the line holds $($sentences.Count[$i]) sentences, put each on its own line"
            }
        }
        foreach ($index in $read.Unreasoned)
        {
            New-DocsCheckFinding -Path $doc.Path -LineNumber ($index + 1) -Rule 'sentences' -Message "the waiver names no reason and waives nothing, write $script:WaiverForm"
        }
        foreach ($waiver in $read.Waivers)
        {
            if (-not $waiver.IsProse -or (Split-DocsCheckSentence -Line $doc.Lines[$waiver.Line]).Parts.Count -lt 2)
            {
                New-DocsCheckFinding -Path $doc.Path -LineNumber ($waiver.Comment + 1) -Rule 'sentences' -Message 'the waiver is not needed, the line below it holds no second sentence, remove the comment'
            }
        }
    }
}

function Repair-DocsCheckSentence
{
    <#
    .SYNOPSIS
    Rewrites the reported lines of the files and returns how much changed.
    .DESCRIPTION
    Line endings, a byte order mark and every other byte stay, and a new line takes the ending of the line that it comes from.
    A file with a line to rewrite that is not valid UTF-8 throws, because it could not be written back unchanged.
    Folders are the folders of documents beside docs/, whose records stay as they are.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Lines and Files, the numbers of those that changed.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Paths,

        [AllowEmptyCollection()]
        [string[]]$Folders = @()
    )

    $strict = [System.Text.UTF8Encoding]::new($false, $true)
    $lines = 0
    $files = 0
    foreach ($relative in $Paths)
    {
        $file = Read-DocsCheckFile -Root $Root -RelativePath $relative
        $doc = ConvertTo-DocsCheckDocument -Path $relative -Text $file.Text -ByteCount $file.ByteCount -Folders $Folders
        $sentences = Get-DocsCheckSentenceRead -Document $doc
        if ($null -eq $sentences -or $sentences.Count.Count -eq 0)
        {
            continue
        }

        $mark = if ($file.Text -cmatch '^\uFEFF') { 1 } else { 0 }
        # The lines at the even positions and their endings between them
        $pieces = $script:LineEnd.Split($file.Text.Substring($mark))
        $fallback = if ($pieces.Length -gt 1) { $pieces[1] } else { "`n" }
        $changed = 0
        foreach ($i in $sentences.Count.Keys)
        {
            if (-not $sentences.Read.Prose[$i])
            {
                continue
            }
            $ending = if (2 * $i + 1 -lt $pieces.Length) { $pieces[2 * $i + 1] } else { $fallback }
            $pieces[2 * $i] = @(ConvertTo-DocsCheckSentenceLine -Line $doc.Lines[$i]) -join $ending
            $changed++
        }
        if ($changed -eq 0)
        {
            continue
        }

        $full = [System.IO.Path]::Combine($Root, $relative)
        try
        {
            $null = $strict.GetString([System.IO.File]::ReadAllBytes($full))
        }
        catch [System.Text.DecoderFallbackException]
        {
            throw [System.IO.InvalidDataException]::new(
                "$relative is not valid UTF-8: $($_.Exception.Message)", $_.Exception)
        }
        [System.IO.File]::WriteAllBytes($full,
            $strict.GetBytes($file.Text.Substring(0, $mark) + [string]::Concat($pieces)))
        $lines += $changed
        $files++
    }

    return [pscustomobject]@{ Lines = $lines; Files = $files }
}

Export-ModuleMember -Function Get-DocsCheckSentenceFinding, Repair-DocsCheckSentence
