# Which files the rules read the comments of, and the comment text of each of their lines. C# files are read by the lexer of CSharpCodeView.psm1.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'JavaScriptLexeme.psm1')

# The files whose comments the rules read, by extension, and the folder of the hooks, which are shell scripts without an extension
$script:CommentExtension = @(
    '.cs', '.c', '.cc', '.cpp', '.cxx', '.h', '.hh', '.hpp', '.hxx', '.inc', '.inl', '.js', '.mjs', '.cjs', '.jsx',
    '.ts', '.tsx', '.cts', '.mts', '.vue', '.css', '.scss', '.uss', '.sql'
    '.ps1', '.psm1', '.psd1', '.py', '.sh', '.yml', '.yaml', '.toml', '.env', '.editorconfig', '.gitignore',
    '.gitattributes', '.gitleaksignore', '.dockerignore', '.npmignore', '.prettierignore', '.eslintignore'
    '.csproj', '.props', '.targets', '.slnx', '.xml', '.xaml', '.axaml', '.uxml', '.config', '.nuspec',
    '.resx', '.dockerfile'
)
$script:ShellFolder = '.githooks/'
# Docker reads # behind an instruction as an argument, and a line such as # check=error=true as a setting
$script:JavaScriptLexeme = [regex]::new((Get-JavaScriptLexemePattern), 'CultureInvariant')
$script:VueScript = [regex]::new('(?<=<script\b[^>]*>)[\s\S]*?(?=</script>)', 'CultureInvariant, IgnoreCase')
$script:DockerComment = [regex]::new('^\s*#(?!\s*(?:syntax|escape|check)\s*=)', 'IgnoreCase, CultureInvariant')

function Get-CommentExtension
{
    <#
    .SYNOPSIS
    The extension by which the rules read the comments of a file, .sh for a hook without one, .dockerfile for every Dockerfile, or $null for a file whose comments they do not read.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    $extension = [System.IO.Path]::GetExtension($RelativePath).ToLowerInvariant()
    if (-not $extension -and $RelativePath -cmatch "^$([regex]::Escape($script:ShellFolder))")
    {
        return '.sh'
    }
    if ([System.IO.Path]::GetFileName($RelativePath) -eq 'Dockerfile')
    {
        return '.dockerfile'
    }
    if ($extension -in $script:CommentExtension)
    {
        return $extension
    }

    return $null
}

function Get-PowerShellCommentText
{
    <#
    .SYNOPSIS
    The comment text of every line of a PowerShell file as its tokeniser reads it, which also reads a file that does not parse.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $tokens = $null
    $errors = $null
    # The tokeniser ends a line at a lone carriage return, which would shift the line numbers
    $null = [System.Management.Automation.Language.Parser]::ParseInput(
        ($Lines -join "`n").Replace("`r", ' '), [ref]$tokens, [ref]$errors)
    $result = [string[]]::new($Lines.Count)
    $pending = [System.Collections.Generic.Queue[object]]::new([object[]]$tokens)
    while ($pending.Count -gt 0)
    {
        $token = $pending.Dequeue()
        # The code in a $(...) of a string holds tokens of its own
        if ($token -is [System.Management.Automation.Language.StringExpandableToken] -and $token.NestedTokens)
        {
            foreach ($nested in $token.NestedTokens)
            {
                $pending.Enqueue($nested)
            }
        }
        if ($token.Kind -ne [System.Management.Automation.Language.TokenKind]::Comment)
        {
            continue
        }

        $text = if ($token.Text -cmatch '^<#') { $token.Text.Substring(2) -replace '#>$', '' }
        else { $token.Text.Substring(1) }
        $number = $token.Extent.StartLineNumber - 1
        foreach ($part in $text.Split("`n"))
        {
            if ($part)
            {
                $result[$number] += $part
            }
            $number++
        }
    }

    return $result
}

function Hide-TemplateText
{
    <#
    .SYNOPSIS
    The lines of JavaScript or TypeScript with the text of each template literal over several lines blanked out, but not the values in it, which are code and can hold a comment.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        # Read only what stands in a script element, because a backtick in the text of a page starts no literal
        [switch]$Vue
    )

    $hide = {
        param($lexeme)
        if (-not $lexeme.Groups['template'].Success -or -not $lexeme.Value.Contains("`n"))
        {
            return $lexeme.Value
        }
        $text = ($lexeme.Value -creplace '[^\n]', ' ').ToCharArray()
        foreach ($hole in $lexeme.Groups['hole'].Captures)
        {
            $hole.Value.CopyTo(0, $text, $hole.Index - $lexeme.Index, $hole.Length)
        }
        return [string]::new($text)
    }
    $code = $Lines -join "`n"
    $hideInPart = { param($part) $script:JavaScriptLexeme.Replace($part.Value, $hide) }
    $hidden = $Vue ? $script:VueScript.Replace($code, $hideInPart) : $script:JavaScriptLexeme.Replace($code, $hide)

    return $hidden.Split("`n")
}

function Get-CommentText
{
    <#
    .SYNOPSIS
    The comment text of every line of a code file, $null for a line without a comment.
    .DESCRIPTION
    Knows // and /* */ (C, C++, JavaScript, TypeScript, Vue and SCSS), /* */ alone (CSS and USS), -- and /* */ (SQL), # (PowerShell, shell, YAML, TOML, Python, Dockerfiles, EditorConfig, .env and the ignore files) with block comments in PowerShell, the docstrings of Python, and HTML comments (the views of WinUI, MAUI and Avalonia, UXML, Vue, MSBuild and other XML).
    In SCSS, // starts a comment only at the start of a line and after white space, a semicolon or a brace, so that the address of an unquoted url() is no comment.
    A docstring is a triple-quoted string that starts a line at the start of the file or after a line of code that ends with a colon.
    In C++, a raw string runs over lines to its own end, and an apostrophe between the digits of a number starts no string.
    In a Dockerfile, # starts a comment only at the start of a line, with or without white space before it, and a line that sets the syntax, the escape character or the checks is no comment.
    In YAML, a quote after a letter or a digit starts no string, as in a plain value that holds an apostrophe, and in Vue an apostrophe there starts none, as in the text of a template.
    A marker inside a string or the text of a template literal is not a comment, and PowerShell files are read by the tokeniser of PowerShell, which knows its here-strings.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Extension
    )

    if ($Extension -in '.ps1', '.psm1', '.psd1')
    {
        return Get-PowerShellCommentText -Lines $Lines
    }

    $xml = $Extension -in '.csproj', '.props', '.targets', '.slnx', '.xml', '.uxml', '.config', '.nuspec', '.resx'
    $javaScript = $Extension -in '.js', '.mjs', '.cjs', '.jsx', '.ts', '.tsx', '.cts', '.mts', '.vue'
    $cpp = $Extension -in '.c', '.cc', '.cpp', '.cxx', '.h', '.hh', '.hpp', '.hxx', '.inc', '.inl'
    $scss = $Extension -eq '.scss'
    $sql = $Extension -eq '.sql'
    $python = $Extension -eq '.py'
    $slashBlock = $javaScript -or $cpp -or $scss -or $sql -or $Extension -in '.css', '.uss'
    $view = $Extension -in '.xaml', '.axaml'
    $html = $xml -or $view -or $Extension -eq '.vue'
    $yaml = $Extension -in '.yml', '.yaml'
    $plain = $Extension -in '.editorconfig', '.env', '.gitignore', '.gitattributes', '.gitleaksignore', '.dockerignore',
    '.npmignore', '.prettierignore', '.eslintignore'
    $hash = $plain -or $yaml -or $Extension -in '.py', '.sh', '.toml', '.dockerfile'
    # In these languages a backslash keeps the next character of a string from ending it
    $escape = $javaScript -or $cpp -or $scss -or $python -or $Extension -in '.css', '.uss'
    # A text file without strings has no quote that could hide a comment marker
    $quotes = if ($javaScript) { '"''`' } elseif ($xml -or $plain -or $view) { '' } else { '"''' }
    $closers = @{ c = '*/'; html = '-->'; doubleDoc = '"""'; singleDoc = "'''"; doubleText = '"""'; singleText = "'''" }

    if ($javaScript -and "$Lines".Contains('`'))
    {
        $Lines = Hide-TemplateText -Lines $Lines -Vue:($Extension -eq '.vue')
    }

    $result = [string[]]::new($Lines.Count)
    $block = ''
    # A string of SQL may run over several lines
    $quote = [char]0
    # The end of the last line of Python code, which says whether a triple-quoted string is a docstring
    $lastCode = ''
    for ($n = 0; $n -lt $Lines.Count; $n++)
    {
        $text = $Lines[$n]
        if ($Extension -eq '.dockerfile' -and -not $script:DockerComment.IsMatch($text))
        {
            continue
        }
        $comment = [System.Text.StringBuilder]::new()
        if (-not $sql)
        {
            $quote = [char]0
        }
        $code = [System.Text.StringBuilder]::new()
        $i = 0
        while ($i -lt $text.Length)
        {
            if ($block)
            {
                $closer = $closers[$block]
                $end = $text.IndexOf($closer, $i, [System.StringComparison]::Ordinal)
                $length = if ($end -lt 0) { $text.Length - $i } else { $end - $i }
                if ($block -cnotmatch 'Text\z')
                {
                    $null = $comment.Append($text.Substring($i, $length))
                }
                if ($end -lt 0)
                {
                    $i = $text.Length
                }
                else
                {
                    $i = $end + $closer.Length
                    $block = ''
                }
                continue
            }

            $c = $text[$i]
            $next = if (($i + 1) -lt $text.Length) { $text[$i + 1] } else { [char]0 }
            if ($quote -ne [char]0)
            {
                if ($escape -and $c -eq '\')
                {
                    $i += 2
                    continue
                }
                if ($c -eq $quote)
                {
                    $quote = [char]0
                    $null = $code.Append($c)
                }
                $i++
                continue
            }

            if ($python -and
                ([string]::CompareOrdinal($text, $i, '"""', 0, 3) -eq 0 -or
                [string]::CompareOrdinal($text, $i, "'''", 0, 3) -eq 0))
            {
                $doc = $code.ToString() -match '^\s*[rRuUbBfF]{0,2}\z' -and ($lastCode -eq '' -or $lastCode -cmatch ':\z')
                $block = $(if ($c -eq '"') { 'double' } else { 'single' }) + $(if ($doc) { 'Doc' } else { 'Text' })
                $null = $code.Append('""')
                $i += 3
            }
            elseif ($cpp -and $c -eq '"' -and $code.ToString() -cmatch '(?:^|\W)(?:u8|[uUL])?R$' -and
                $text.Substring($i) -match '^"(?<delimiter>[^\s()\\"]{0,16})\(')
            {
                $block = 'rawText'
                $closers[$block] = ")$($Matches['delimiter'])`""
                $null = $code.Append('""')
                $i += $Matches[0].Length
            }
            elseif ($cpp -and $c -eq "'" -and $code.ToString() -match "(?:^|[^\w'.])\.?\d[\w'.]*$")
            {
                $null = $code.Append($c)
                $i++
            }
            elseif ($quotes.Contains($c) -and
                -not (($yaml -or ($Extension -eq '.vue' -and $c -eq "'")) -and
                    $i -gt 0 -and [char]::IsLetterOrDigit($text[$i - 1])))
            {
                $quote = $c
                $null = $code.Append($c)
                $i++
            }
            elseif ($javaScript -and $c -eq '\')
            {
                # Outside a string a backslash stands in a regular expression, whose \/ is no comment marker
                $i += 2
            }
            elseif ((($javaScript -or $cpp) -and $c -eq '/' -and $next -eq '/') -or
                ($scss -and $c -eq '/' -and $next -eq '/' -and
                ($i -eq 0 -or [char]::IsWhiteSpace($text[$i - 1]) -or $text[$i - 1] -in ';', '{', '}')) -or
                ($sql -and $c -eq '-' -and $next -eq '-'))
            {
                $null = $comment.Append($text.Substring($i + 2))
                $i = $text.Length
            }
            elseif ($slashBlock -and $c -eq '/' -and $next -eq '*')
            {
                $block = 'c'
                $i += 2
            }
            elseif ($html -and [string]::CompareOrdinal($text, $i, '<!--', 0, 4) -eq 0)
            {
                $block = 'html'
                $i += 4
            }
            elseif ($hash -and $c -eq '#' -and ($python -or $i -eq 0 -or [char]::IsWhiteSpace($text[$i - 1])))
            {
                $null = $comment.Append($text.Substring($i + 1))
                $i = $text.Length
            }
            else
            {
                $null = $code.Append($c)
                $i++
            }
        }

        $trimmed = $code.ToString().Trim()
        # A line that only closes or holds a docstring is no line of code
        if ($python -and $trimmed -ne '' -and $trimmed -ne '""')
        {
            $lastCode = $trimmed
        }

        if ($comment.Length -gt 0)
        {
            $result[$n] = $comment.ToString()
        }
    }

    return $result
}

Export-ModuleMember -Function Get-CommentExtension, Get-CommentText
