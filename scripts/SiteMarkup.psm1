# The texts in the markup of a website for the rule sentence-case: those between the tags and in the attributes.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CSharpCodeView.psm1')
Import-Module (Join-Path $PSScriptRoot 'SiteScript.psm1')
Import-Module (Join-Path $PSScriptRoot 'SiteText.psm1')

$script:Attributes = '(?<attributes>(?:"[^"]*"|''[^'']*''|[^''">])*)'
$script:Token = [regex]::new(
    '<!--[\s\S]*?-->' +
    '|\{\{(?<expression>[\s\S]*?)\}\}' +
    "|<(?<raw>script|style)(?![\w:.-])$script:Attributes>(?<body>[\s\S]*?)</\k<raw>\s*>" +
    "|<(?<close>/?)(?<tag>[A-Za-z][\w:.-]*)$script:Attributes>" +
    '|<![^>]*>', 'IgnoreCase')
$script:Attribute = [regex]::new('(?<![^\s])(?<name>[^\s=/"'']+)\s*=\s*(?:"(?<value>[^"]*)"|''(?<value>[^'']*)''|(?<value>[^\s"''>][^\s>]*))')
# A slash at the end closes the tag, unless it is the end of a value without quotation marks
$script:SelfClosing = [regex]::new('(?<!=\s*[^\s"''>][^\s>]*)/\z')
# The value of v-text and of a bound attribute is an expression
$script:LabelAttribute = [regex]::new(
    '^(?:(?<bound>)(?<name>v-text)|(?<bound>:|v-bind:)?(?!v-)' +
    "(?<name>(?:[a-z][\w-]*-)?(?:$(Get-ShownNamePattern))|aria-(?:braillelabel|roledescription|valuetext)))\z",
    'IgnoreCase')
# The value of an <input> is a label only when the input is a button
$script:ButtonValue = [regex]::new('^(?<bound>:|v-bind:)?(?<name>value)\z', 'IgnoreCase')
$script:ButtonType = 'button', 'reset', 'submit'

$script:VoidTag = 'area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'source', 'track', 'wbr'
# These stand inside a sentence, so their text belongs to the text around them
$script:InlineTag = @(
    'a', 'abbr', 'b', 'bdi', 'bdo', 'cite', 'code', 'data', 'del', 'dfn', 'em', 'i', 'ins', 'kbd', 'mark'
    'nuxtlink', 'q', 'routerlink', 's', 'samp', 'small', 'span', 'strong', 'sub', 'sup', 'time', 'u', 'var', 'wbr')
# Their text is a label from its first word on. Another text may be a part of a sentence, such as the "or" between two buttons
$script:LabelTag = @(
    'button', 'caption', 'dt', 'figcaption', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6'
    'label', 'legend', 'option', 'summary', 'th', 'title')
$script:CodeTag = 'code', 'kbd', 'pre', 'samp', 'var'
# The blocks of a component beside its template hold data or notes
$script:BlockTag = 'docs', 'i18n'
# A page may leave out these end tags. Each element ends where one of the named ones starts
$script:ImpliedEnd = @{
    dd = 'dd', 'dt'
    dt = 'dd', 'dt'
    li = @('li')
    optgroup = @('optgroup')
    option = 'optgroup', 'option'
    p = @(
        'address', 'article', 'aside', 'blockquote', 'details', 'dialog', 'div', 'dl', 'fieldset', 'figcaption', 'figure'
        'footer', 'form', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'header', 'hgroup', 'hr', 'main', 'menu', 'nav', 'ol', 'p'
        'pre', 'search', 'section', 'table', 'ul')
    rp = 'rp', 'rt'
    rt = 'rp', 'rt'
    tbody = 'tbody', 'tfoot', 'thead'
    td = 'tbody', 'td', 'tfoot', 'th', 'thead', 'tr'
    tfoot = 'tbody', 'tfoot', 'thead'
    th = 'tbody', 'td', 'tfoot', 'th', 'thead', 'tr'
    thead = 'tbody', 'tfoot', 'thead'
    tr = 'tbody', 'tfoot', 'thead', 'tr'
}
# What stands for a value in a text, as in the strings of a script. The rule reads it as a word without a case
$script:Value = '{}'

function New-SiteNode
{
    <#
    .SYNOPSIS
    An element of the markup, with what it takes over from the element around it.
    .DESCRIPTION
    Its text keeps its form with translate="no" and in another language, until an element in it says otherwise.
    Code keeps its form with everything in it.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'It returns an object and changes nothing')]
    [OutputType([hashtable])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$ParentNode,

        [Parameter(Mandatory)]
        [string]$Tag,

        [Parameter(Mandatory)]
        [int]$Position,

        [Parameter(Mandatory)]
        [System.Text.RegularExpressions.Group]$Attributes
    )

    $node = @{
        Parent = $ParentNode
        Tag = $Tag
        Position = $Position
        IsForeign = $ParentNode.IsForeign
        IsFixed = $ParentNode.IsFixed
        IsCode = $ParentNode.IsCode -or $Tag -in $script:CodeTag -or
        ($null -eq $ParentNode.Parent -and $Tag -in $script:BlockTag)
        Children = [System.Collections.Generic.List[hashtable]]::new()
    }
    foreach ($attribute in $script:Attribute.Matches($Attributes.Value))
    {
        $value = $attribute.Groups['value'].Value
        switch ($attribute.Groups['name'].Value)
        {
            'lang' { $node.IsForeign = $value -notmatch '^en\b' }
            'translate' { $node.IsFixed = $value -eq 'no' }
        }
    }
    $node.Verbatim = $node.IsForeign -or $node.IsFixed

    return $node
}

function Get-KeptCount
{
    <#
    .SYNOPSIS
    How many of the open elements of a page stay open when an element starts, because a page may leave out some end tags.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.Generic.List[hashtable]]$OpenNode,

        [Parameter(Mandatory)]
        [string]$Tag
    )

    $kept = $OpenNode.Count
    for ($n = $OpenNode.Count - 1; $n -gt 0; $n--)
    {
        $openTag = $OpenNode[$n].Tag
        $ends = $script:ImpliedEnd[$openTag]
        if ($null -ne $ends -and $Tag -in $ends)
        {
            $kept = $n
        }
        elseif ($null -eq $ends -and $openTag -notin $script:InlineTag)
        {
            # An element such as a list or a table keeps what is around it open
            break
        }
    }

    return $kept
}

function Get-AttributeLabel
{
    <#
    .SYNOPSIS
    The texts in the attributes of one tag.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Tag,

        [Parameter(Mandatory)]
        [System.Text.RegularExpressions.Group]$Attributes,

        [Parameter(Mandatory)]
        [int]$TagLine,

        [Parameter(Mandatory)]
        [int[]]$LineStart
    )

    $labels = [System.Collections.Generic.List[object]]::new()
    $all = $script:Attribute.Matches($Attributes.Value)
    $types = @($all | Where-Object { $_.Groups['name'].Value -eq 'type' } | ForEach-Object { $_.Groups['value'].Value })
    $isButton = $Tag -eq 'input' -and $types.Count -gt 0 -and $types[0] -in $script:ButtonType
    foreach ($attribute in $all)
    {
        $label = $script:LabelAttribute.Match($attribute.Groups['name'].Value)
        if ($isButton -and -not $label.Success)
        {
            $label = $script:ButtonValue.Match($attribute.Groups['name'].Value)
        }
        if (-not $label.Success)
        {
            continue
        }

        $name = $label.Groups['name'].Value
        $value = $attribute.Groups['value']
        $place = @{ Position = $Attributes.Index + $value.Index; LineStart = $LineStart; AlsoLine = $TagLine }
        if ($label.Groups['bound'].Success)
        {
            $isStart = $name -notin 'placeholder', 'v-text'
            $labels.AddRange(@(Get-ExpressionLabel -Name $name -ExpressionText $value.Value -WholeStart:$isStart @place))
            continue
        }

        # A placeholder may show an example of the input, which starts as it likes
        $text = @{
            Name = $name
            TextPart = @{ Text = $value.Value; Position = $place.Position }
            LineStart = $LineStart
            AlsoLine = $TagLine
            OpenStart = $name -eq 'placeholder'
        }
        $labels.Add((New-SiteLabel @text))
    }

    return $labels.ToArray()
}

function Get-RunPart
{
    <#
    .SYNOPSIS
    The parts of the text of an element that stands inside a sentence.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$SiteNode
    )

    if ($SiteNode.Verbatim -or $SiteNode.IsCode)
    {
        return @(@{ Text = $script:Value; Position = $SiteNode.Position })
    }

    return @(foreach ($child in $SiteNode.Children)
        {
            $child.ContainsKey('Tag') ? (Get-RunPart -SiteNode $child) : $child
        })
}

function Test-HasText
{
    <#
    .SYNOPSIS
    Whether a text or an element that stands inside a sentence shows a word or a value.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$SiteNode
    )

    $parts = @($SiteNode.ContainsKey('Tag') ? (Get-RunPart -SiteNode $SiteNode) : $SiteNode)

    return @($parts | Where-Object { $_.Text -match '[\p{L}\p{N}{]' }).Count -gt 0
}

function Test-LabelStart
{
    <#
    .SYNOPSIS
    Whether the text of an element is a label from its first word on.
    .DESCRIPTION
    That is so for an element such as a button, and for the only element with a text in it, such as the <span> of the button.
    With two of them the first can be the name of an icon, so only a single one is the label.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$SiteNode
    )

    if ($SiteNode.Tag -in $script:LabelTag)
    {
        return $true
    }
    if ($null -eq $SiteNode.Parent -or $SiteNode.Tag -notin $script:InlineTag)
    {
        return $false
    }

    $holders = @($SiteNode.Parent.Children | Where-Object {
            (-not $_.ContainsKey('Tag') -or $_.Tag -in $script:InlineTag) -and (Test-HasText -SiteNode $_)
        })

    if ($holders.Count -ne 1 -or -not [object]::ReferenceEquals($holders[0], $SiteNode))
    {
        return $false
    }

    return Test-LabelStart -SiteNode $SiteNode.Parent
}

function Get-InnerLabel
{
    <#
    .SYNOPSIS
    The texts of the English elements inside an element of a sentence that keeps its form.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$SiteNode,

        [Parameter(Mandatory)]
        [int[]]$LineStart
    )

    if ($SiteNode.Verbatim)
    {
        return Get-NodeLabel -SiteNode $SiteNode -LineStart $LineStart
    }

    return @(foreach ($child in @($SiteNode.Children | Where-Object { $_.ContainsKey('Tag') }))
        {
            Get-InnerLabel -SiteNode $child -LineStart $LineStart
        })
}

function Get-NodeLabel
{
    <#
    .SYNOPSIS
    The texts between the tags of an element and of the elements in it.
    .DESCRIPTION
    An element that stands inside a sentence belongs to the text around it. Without such a text each element has a label of its own.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$SiteNode,

        [Parameter(Mandatory)]
        [int[]]$LineStart
    )

    $labels = [System.Collections.Generic.List[object]]::new()
    if ($SiteNode.Verbatim -or $SiteNode.IsCode)
    {
        # An element in it can be in English again
        foreach ($child in @($SiteNode.Children | Where-Object { $_.ContainsKey('Tag') }))
        {
            $labels.AddRange(@(Get-NodeLabel -SiteNode $child -LineStart $LineStart))
        }

        return $labels.ToArray()
    }

    $texts = @($SiteNode.Children | Where-Object { -not $_.ContainsKey('Tag') -and (Test-HasText -SiteNode $_) })
    $hasText = $texts.Count -gt 0
    $run = [System.Collections.Generic.List[object]]::new()
    $place = @{
        Name = "The text of <$($SiteNode.Tag)>"
        LineStart = $LineStart
        AlsoLine = Get-LineNumber -LineStart $LineStart -Offset $SiteNode.Position
    }
    $isOpen = -not (Test-LabelStart -SiteNode $SiteNode)
    foreach ($child in $SiteNode.Children)
    {
        if (-not $child.ContainsKey('Tag'))
        {
            $run.Add($child)
        }
        elseif ($hasText -and $child.Tag -in $script:InlineTag)
        {
            $run.AddRange(@(Get-RunPart -SiteNode $child))
            $labels.AddRange(@(Get-InnerLabel -SiteNode $child -LineStart $LineStart))
        }
        else
        {
            if ($run.Count -gt 0)
            {
                $label = New-SiteLabel -TextPart $run.ToArray() -OpenStart:$isOpen @place
                $labels.Add($label)
                $run.Clear()
                # What follows an icon or a field starts the text, and what follows a text goes on with it
                $isOpen = $isOpen -or $label.Word.Count -gt 0
            }
            $labels.AddRange(@(Get-NodeLabel -SiteNode $child -LineStart $LineStart))
            $isOpen = $isOpen -or (Test-HasText -SiteNode $child)
        }
    }
    if ($run.Count -gt 0)
    {
        $labels.Add((New-SiteLabel -TextPart $run.ToArray() -OpenStart:$isOpen @place))
    }

    return $labels.ToArray()
}

function Get-MarkupLabel
{
    <#
    .SYNOPSIS
    The texts of a component of Vue or of a page of HTML.
    .DESCRIPTION
    The texts that New-SiteNode names keep their form.
    IsPage says that it is a page of HTML, which may leave out end tags.
    #>
    [OutputType([object[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Markup,

        [Parameter(Mandatory)]
        [int[]]$LineStart,

        [switch]$IsPage
    )

    $labels = [System.Collections.Generic.List[object]]::new()
    $root = @{
        Parent = $null
        Tag = 'root'
        Position = 0
        IsForeign = $false
        IsFixed = $false
        IsCode = $false
        Verbatim = $false
        Children = [System.Collections.Generic.List[hashtable]]::new()
    }
    $open = [System.Collections.Generic.List[hashtable]]::new()
    $open.Add($root)
    # Whether an expression is the whole text of its element shows only at the end of the element
    $expressions = [System.Collections.Generic.List[hashtable]]::new()
    $end = 0
    foreach ($token in $script:Token.Matches($Markup))
    {
        $parent = $open[$open.Count - 1]
        if ($token.Index -gt $end)
        {
            $parent.Children.Add(@{ Text = $Markup.Substring($end, $token.Index - $end); Position = $end })
        }
        $end = $token.Index + $token.Length

        if ($token.Groups['expression'].Success)
        {
            $parent.Children.Add(@{ Text = $script:Value; Position = $token.Index })
            if (-not $parent.Verbatim -and -not $parent.IsCode)
            {
                $expressions.Add(@{ Node = $parent; Source = $token.Groups['expression'] })
            }
        }
        elseif ($token.Groups['raw'].Success)
        {
            # Only a component has a script whose members the page shows
            if ($token.Groups['raw'].Value -eq 'script' -and -not $IsPage)
            {
                $labels.AddRange(@(Get-MemberLabel -ScriptBody $token.Groups['body'] -LineStart $LineStart))
            }
        }
        elseif ($token.Groups['close'].Length -gt 0)
        {
            $at = $open.FindLastIndex([Predicate[hashtable]] { param($node) $node.Tag -eq $token.Groups['tag'].Value })
            if ($at -gt 0)
            {
                $open.RemoveRange($at, $open.Count - $at)
            }
        }
        elseif ($token.Groups['tag'].Success)
        {
            $attributes = $token.Groups['attributes']
            if ($IsPage)
            {
                $kept = Get-KeptCount -OpenNode $open -Tag $token.Groups['tag'].Value
                $open.RemoveRange($kept, $open.Count - $kept)
                $parent = $open[$open.Count - 1]
            }
            $place = @{ ParentNode = $parent; Tag = $token.Groups['tag'].Value; Position = $token.Index }
            $node = New-SiteNode -Attributes $attributes @place
            $parent.Children.Add($node)
            if (-not $node.Verbatim -and -not $node.IsCode)
            {
                $line = Get-LineNumber -LineStart $LineStart -Offset $token.Index
                $place = @{ Tag = $node.Tag; TagLine = $line; LineStart = $LineStart }
                $labels.AddRange(@(Get-AttributeLabel -Attributes $attributes @place))
            }
            if (-not $script:SelfClosing.IsMatch($attributes.Value) -and $node.Tag -notin $script:VoidTag)
            {
                $open.Add($node)
            }
        }
    }
    if ($end -lt $Markup.Length)
    {
        $open[$open.Count - 1].Children.Add(@{ Text = $Markup.Substring($end); Position = $end })
    }

    foreach ($expression in $expressions)
    {
        $holders = @($expression.Node.Children | Where-Object { Test-HasText -SiteNode $_ })
        $text = @{
            Name = "The text of <$($expression.Node.Tag)>"
            ExpressionText = $expression.Source.Value
            Position = $expression.Source.Index
            LineStart = $LineStart
            AlsoLine = Get-LineNumber -LineStart $LineStart -Offset $expression.Node.Position
            WholeStart = $holders.Count -eq 1 -and (Test-LabelStart -SiteNode $expression.Node)
        }
        $labels.AddRange(@(Get-ExpressionLabel @text))
    }
    $labels.AddRange(@(Get-NodeLabel -SiteNode $root -LineStart $LineStart))

    return $labels.ToArray()
}

Export-ModuleMember -Function 'Get-MarkupLabel'
