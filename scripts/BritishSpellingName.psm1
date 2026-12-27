# Which places of a word make it part of a name of code, of a path or of an address, so that it is no prose and keeps its spelling.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# What stands directly before a word that names something: a member or a file extension (x.word), a variable, an attribute or a decorator, a tag or a placeholder, an anchor, a value (a=word), an option or a parameter (-word, --word) and a part of a qualified name (a:word, a::word)
$script:Before = [regex]::new('(?:(?<!\.)\.|[$@#%=]|</?|(?<!\w)-{1,2}|->|::|(?<=\w):|(?<![\w\s]):)\z', 'CultureInvariant')
# The verb or the noun of a command such as Verb-Noun, whose word starts with a capital
$script:Verb = [regex]::new('\G-\p{Lu}', 'CultureInvariant')
$script:Noun = [regex]::new('(?<![\w-])\p{Lu}\p{Ll}+-\z', 'CultureInvariant')
# What stands directly after it: a member or a file extension (word.x), a call, a value (word=x, word:x, word="x"), a qualified name (word::x) and the end of a placeholder
$script:After = [regex]::new('\G(?:\.\w|\(\)|=["''\w{]|:[\w#{$-]|::|\}|%(?!\s))', 'CultureInvariant')
# A separator of a path, together with a sign that the run of characters is one: a file extension, a second separator or a root
$script:Path = [regex]::new(
    '^[(\["''<]*(?:~|\.{1,2})?[\\/]|[\\/][^\\/]*[\\/]|[\\/].*\.[A-Za-z0-9]{1,8}(?![A-Za-z0-9])|\.[A-Za-z0-9]{1,8}[\\/]',
    'CultureInvariant')
$script:Address = [regex]::new('[a-z][a-z0-9+.-]*://|^[(\["''<]*www\.|[\w.+-]+@[\w-]+\.\w', 'IgnoreCase, CultureInvariant')

function Test-SpellingName
{
    <#
    .SYNOPSIS
    Whether the word at Index of a text belongs to an address, a path or a name of code.
    .DESCRIPTION
    The run of characters without white space around the word decides for an address and a path.
    The characters directly before and after the word decide for a name.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Text,

        [Parameter(Mandatory)]
        [int]$Index,

        [Parameter(Mandatory)]
        [int]$Length
    )

    $start = $Index
    while ($start -gt 0 -and -not [char]::IsWhiteSpace($Text[$start - 1]))
    {
        $start--
    }
    $end = $Index + $Length
    while ($end -lt $Text.Length -and -not [char]::IsWhiteSpace($Text[$end]))
    {
        $end++
    }
    $run = $Text.Substring($start, $end - $start)

    if ($script:Address.IsMatch($run) -or ($run.IndexOfAny([char[]]'\/') -ge 0 -and $script:Path.IsMatch($run)))
    {
        return $true
    }

    $before = $Text.Substring($start, $Index - $start)
    if ([char]::IsUpper($Text[$Index]) -and
        ($script:Verb.IsMatch($Text, $Index + $Length) -or $script:Noun.IsMatch($before)))
    {
        return $true
    }

    return $script:Before.IsMatch($before) -or $script:After.IsMatch($Text, $Index + $Length)
}

Export-ModuleMember -Function Test-SpellingName
