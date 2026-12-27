# The pieces of JavaScript and TypeScript that no check may read as code: comments, strings, template literals and regular expressions.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The value in a template literal, which can hold strings, a template literal of its own and brackets
$script:Hole = (
    '\$\{(?>[^{}`''"]+|''(?:[^''\\\n]|\\.)*''|"(?:[^"\\\n]|\\.)*"|`(?:[^`\\]|\\.)*`|' +
    '\{(?<deep>)|\}(?<-deep>))*(?(deep)(?!))\}')
# The comments, the strings, the template literals and the regular expressions of JavaScript and TypeScript, found leftmost first.
# A slash starts a regular expression where no name, number, ) or ] ends before it, or after a keyword that takes an expression
$script:Lexeme = (
    '(?<comment>//[^\n]*|/\*[\s\S]*?(?:\*/|\z))' +
    '|(?<string>''(?:[^''\\\n]|\\[\s\S])*''?|"(?:[^"\\\n]|\\[\s\S])*"?)' +
    '|(?<template>`(?:[^`\\$]|\\[\s\S]|\$(?!\{)|' +
    "(?<hole>$script:Hole)" + ')*`)' +
    '|(?<regex>(?:(?<![\w$)\]]\s*)|(?<=(?<![\w$.])(?:await|case|delete|do|else|in|instanceof|new|of|return|throw|typeof|void|yield)\s*))/(?![/*])(?:[^/\\\[\n]|\\.|\[(?:[^\]\\\n]|\\.)*\])+/[A-Za-z]*)')

function Get-JavaScriptHolePattern
{
    <#
    .SYNOPSIS
    The pattern for a value in a template literal, from its dollar sign to its closing bracket.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    return $script:Hole
}

function Get-JavaScriptLexemePattern
{
    <#
    .SYNOPSIS
    The pattern with the groups comment, string, template and regex, and the group hole for the values in a template literal.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param()

    return $script:Lexeme
}

Export-ModuleMember -Function 'Get-JavaScriptHolePattern', 'Get-JavaScriptLexemePattern'
