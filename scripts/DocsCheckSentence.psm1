# Where a line of prose holds the end of one sentence and the start of another.
# The functions read one line and know nothing about Markdown blocks, which DocsCheckSentenceLine.psm1 classifies.
#
# The text segmentation of the platform is not used, because it ends a sentence after "e.g." and "Dr.", inside "(see X. Y)" and inside
# "**Rule.** Text". A false finding blocks a commit, so the rules here are narrower and fixed.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A full stop, question mark or exclamation mark, the closing marks that belong to it, white space, and an upper-case letter
# after any opening marks, or else code, a link, bold text, a digit or a name that starts with a dot. 2018, 2019, 201C and 201D are the typographic quotation marks.
# The character 1 is what Hide-DocsCheckSentenceText leaves of a code span and of the target of a link, which belongs to the closing marks.
# The target itself stands in the pattern for the quick test of a line that still has it.
$script:Candidate = [regex]::new(
    '([.?!]+)((?:[)\]"''\u201D\u2019*_~]|(?<=\])(?:\x01+|\(.*?\)))*)([ \t]+)(?=[("\u201C\u2018\[*_]*\p{Lu}|[`\[0-9\x01]|\*\*|\.\p{L})',
    'CultureInvariant')
$script:UpperStart = [regex]::new('\G[("\u201C\u2018\[*_]*\p{Lu}', 'CultureInvariant')
# What else starts a sentence, only after a single full stop: code, a link, bold text, a name such as .NET or .editorconfig, or a number that is no list number
$script:MarkStart = [regex]::new('\G(?:`|\[(?!\^)|\*\*|\.(?=\p{L})|(?![0-9]+[.)](?:[ \t]|\z))[0-9])', 'CultureInvariant')
$script:LineStart = [regex]::new('^((?:[ \t]*>)*[ \t]*)((?:[-*+]|[0-9]+[.)]|[A-Za-z][.)])[ \t]+(?:\[[ xX]\][ \t]+)?)?', 'CultureInvariant')
# One bold or italic part from the start to the end. A mark inside a word, as in snake_case, and the marks of a part inside it do not end it.
$script:LeadIn = [regex]::new('^(?>(\*\*|__|\*|_))(?!\s)(?:(?!(?<![\s*_])\1(?![\p{L}\p{N}*_])).)+\1[.?!]*\z', 'CultureInvariant, Singleline')

$script:CodeSpan = [regex]::new('(`+)(?!`)[\s\S]*?(?<!`)\1(?!`)', 'CultureInvariant')
$script:Markup = [regex]::new('<!--[\s\S]*?-->|</?[A-Za-z][^>]*>|<[A-Za-z][A-Za-z0-9+.-]*:[^>\s]*>', 'CultureInvariant')
$script:LinkTarget = [regex]::new('\]\((?:[^()\s]|\([^()]*\))*(?:\s+(?:"[^"]*"|''[^'']*''))?\)', 'CultureInvariant')
# Parentheses in pairs belong to the address, and the mark that ends bold or italic text behind it does not
$script:Url = [regex]::new('https?://(?>\([^\s<>()]*\)|[^\s<>)\]])*(?:\([^\s<>()]*\)|[^\s<>)\].,;:!?''"*_])', 'CultureInvariant, IgnoreCase')
$script:Blank = [System.Text.RegularExpressions.MatchEvaluator] { param($match) [string]::new([char]1, $match.Length) }
$script:BlankTarget = [System.Text.RegularExpressions.MatchEvaluator] { param($match) "]$([string]::new([char]1, $match.Length - 1))" }

$script:LastToken = [regex]::new('\S*\z', 'CultureInvariant')
$script:OpeningMarks = [regex]::new('^[("\u201C\u2018\[*_]+', 'CultureInvariant')
$script:ClosingMarks = [regex]::new('[*_]+\z', 'CultureInvariant')
$script:Initials = [regex]::new('^(?:\p{L}|(?:\p{L}\.)+\p{L})\z', 'CultureInvariant')
$script:Number = [regex]::new('^[0-9]+\z', 'CultureInvariant')
$script:LastWord = [regex]::new('(\p{L}+)[^A-Za-z0-9]*\z', 'CultureInvariant')
$script:Abbreviation = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
        'etc', 'vs', 'no', 'nos', 'approx', 'cf', 'ca', 'al', 'fig', 'figs', 'eq', 'ex', 'resp', 'incl', 'esp', 'viz',
        'eg', 'ie'
        'mr', 'mrs', 'dr', 'prof', 'sr', 'jr', 'st', 'inc', 'ltd', 'co', 'vol', 'ch', 'sec', 'pp', 'dept', 'est', 'tel'),
    [System.StringComparer]::Ordinal)
# What is an abbreviation only where no capital letter follows, not even one in a link, because the same word can end a sentence, as "art." and "min." do
$script:NumberAbbreviation = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
        'max', 'min', 'ver', 'sect', 'art', 'para', 'ref', 'refs', 'opt', 'jan', 'feb', 'mar', 'apr', 'jun', 'jul', 'aug',
        'sep', 'sept', 'oct', 'nov', 'dec'), [System.StringComparer]::Ordinal)
# A number after one of these words is a label, as in "step 1."
$script:Label = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
        'step', 'section', 'rule', 'item', 'point', 'phase', 'part', 'figure', 'fig', 'table', 'chapter', 'number', 'no',
        'issue'), [System.StringComparer]::Ordinal)

function Hide-DocsCheckSentenceText
{
    <#
    .SYNOPSIS
    The text with everything that cannot hold a sentence boundary replaced character for character: inline code, comments, HTML tags, link targets and URLs.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $masked = $script:CodeSpan.Replace($Text, $script:Blank)
    $masked = $script:Markup.Replace($masked, $script:Blank)
    $masked = $script:LinkTarget.Replace($masked, $script:BlankTarget)

    return $script:Url.Replace($masked, $script:Blank)
}

function Test-DocsCheckSentenceOpen
{
    <#
    .SYNOPSIS
    Whether a parenthesis, bracket or quotation mark that the text opens is still open at its end.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $parenthesis = 0
    $bracket = 0
    $curly = 0
    $straight = 0
    foreach ($character in $Text.ToCharArray())
    {
        switch ([int]$character)
        {
            0x28 { $parenthesis++ }
            0x29 { $parenthesis = [math]::Max(0, $parenthesis - 1) }
            0x5B { $bracket++ }
            0x5D { $bracket = [math]::Max(0, $bracket - 1) }
            0x201C { $curly++ }
            0x201D { $curly = [math]::Max(0, $curly - 1) }
            0x22 { $straight++ }
        }
    }

    return $parenthesis -gt 0 -or $bracket -gt 0 -or $curly -gt 0 -or $straight % 2 -eq 1
}

function Test-DocsCheckAbbreviation
{
    <#
    .SYNOPSIS
    Whether the full stop after this text belongs to an abbreviation, an initial or a numbered label.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Before,

        # Whether no capital letter follows, but a number, code, a link or bold text
        [switch]$BeforeMark
    )

    $last = $script:LastToken.Match($Before)
    $token = $script:ClosingMarks.Replace($script:OpeningMarks.Replace($last.Value, ''), '')
    $word = $token.ToLowerInvariant()
    # Ms. is a title, and ms the unit that can end a sentence
    if ($token -ceq 'Ms' -or $script:Initials.IsMatch($token) -or $script:Abbreviation.Contains($word) -or
        ($BeforeMark -and $script:NumberAbbreviation.Contains($word)))
    {
        return $true
    }
    if (-not $script:Number.IsMatch($token))
    {
        return $false
    }

    $label = $script:LastWord.Match($Before.Substring(0, $last.Index))

    return $label.Success -and $script:Label.Contains($label.Groups[1].Value.ToLowerInvariant())
}

function Split-DocsCheckSentence
{
    <#
    .SYNOPSIS
    Splits one line of prose into its sentences.
    .DESCRIPTION
    A sentence starts with an upper-case letter. After a full stop it may also start with inline code, a link, bold text, a name
    that starts with a dot or a number that is no list number.
    Some words, such as "max." and "Dec.", are an abbreviation only where no capital letter follows.
    There is no boundary after an abbreviation, an initial, a dotted abbreviation or a numbered label, inside an ellipsis, inside
    parentheses, brackets or quotation marks that are still open, inside inline code, a link target, a URL or an HTML tag, and after
    a bold or italic lead-in that is the whole first sentence.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Head, Next and Parts, the sentences.
    Head is what precedes the text in the first line (indentation, quotation marks and a list marker), and Next what precedes it in every later line (the same with the marker replaced by spaces).
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    $start = $script:LineStart.Match($Line)
    $head = $start.Groups[1].Value
    $marker = $start.Groups[2].Value
    $text = $Line.Substring($head.Length + $marker.Length)
    $parts = [System.Collections.Generic.List[string]]::new()
    $from = 0
    if ($script:Candidate.IsMatch($text))
    {
        $masked = Hide-DocsCheckSentenceText -Text $text
        foreach ($match in $script:Candidate.Matches($masked))
        {
            $run = $match.Groups[1].Value
            $end = $match.Index + $run.Length + $match.Groups[2].Length
            $next = $match.Index + $match.Length
            $beforeMark = -not $script:UpperStart.IsMatch($masked, $next)
            if ($beforeMark -and ($run -cne '.' -or -not $script:MarkStart.IsMatch($text, $next)))
            {
                continue
            }
            $before = $masked.Substring($from, $match.Index - $from)
            if ($run.Contains('.') -and
                ($run.Length -gt 1 -or (Test-DocsCheckAbbreviation -Before $before -BeforeMark:$beforeMark)))
            {
                continue
            }
            if (Test-DocsCheckSentenceOpen -Text $masked.Substring(0, $end))
            {
                continue
            }
            if ($parts.Count -eq 0 -and $script:LeadIn.IsMatch($masked.Substring(0, $end)))
            {
                continue
            }
            $parts.Add($text.Substring($from, $end - $from))
            $from = $end + $match.Groups[3].Length
        }
    }
    $parts.Add($text.Substring($from))

    return [pscustomobject]@{
        Head = "$head$marker"
        Next = "$head$([string]::new(' ', $marker.Length))"
        Parts = $parts.ToArray()
    }
}

function Test-DocsCheckSentenceCandidate
{
    <#
    .SYNOPSIS
    Whether a line can hold two sentences at all, which is a quick test before Split-DocsCheckSentence.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    return $script:Candidate.IsMatch($Line)
}

function ConvertTo-DocsCheckSentenceLine
{
    <#
    .SYNOPSIS
    The lines that replace a line of prose: one per sentence, the later sentences of a list item indented under its text.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Line
    )

    $split = Split-DocsCheckSentence -Line $Line
    $prefix = $split.Head
    foreach ($part in $split.Parts)
    {
        "$prefix$part"
        $prefix = $split.Next
    }
}

Export-ModuleMember -Function Split-DocsCheckSentence, Test-DocsCheckSentenceCandidate, ConvertTo-DocsCheckSentenceLine
