# The line endings of the tracked files against .gitattributes, in the index and in the working tree.
# docs/500-operations/030-local-check.md#the-general-steps describes the step that uses it.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')

# i/<index> w/<working tree> attr/<attributes><tab><path>, as git ls-files --eol writes it
$script:Entry = [regex]::new('^i/(?<index>\S*)\s+w/(?<tree>\S*)\s+attr/(?<attribute>[^\t]*)\t(?<path>.+)\z', 'CultureInvariant, Singleline')

function Get-LineEndingProblem
{
    <#
    .SYNOPSIS
    One line for each tracked file whose line endings differ from what .gitattributes says, as path: message.
    .DESCRIPTION
    A file with the attribute -text is stored byte for byte, and a file without an attribute has no rule, so both pass.
    A binary file and one without a line ending pass too.
    #>
    [OutputType([string[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root
    )

    $output = (Invoke-Git -Path $Root -ArgumentList @('ls-files', '--eol', '-z') -OnFailure Result)
    if ($output.ExitCode -ne 0)
    {
        throw "git ls-files --eol failed (exit code $($output.ExitCode)): $($output.Error.Trim())"
    }

    $problems = foreach ($line in $output.Output.Split([char]0, [System.StringSplitOptions]::RemoveEmptyEntries))
    {
        $entry = $script:Entry.Match($line)
        if (-not $entry.Success)
        {
            throw "git ls-files --eol wrote a line that cannot be read: $line"
        }
        $attribute = $entry.Groups['attribute'].Value.Trim()
        $index = $entry.Groups['index'].Value
        if (-not $attribute -or $attribute -cmatch '(?:^|\s)-text\b' -or $index -ceq '-text')
        {
            continue
        }

        $path = $entry.Groups['path'].Value
        $tree = $entry.Groups['tree'].Value
        $expected = $attribute -cmatch '\beol=(?<eol>crlf|lf)\b' ? $Matches['eol'] : ''
        if ($index -cin 'crlf', 'mixed')
        {
            "${path}: the repository holds it with $($index -ceq 'mixed' ? 'mixed line endings' : 'CRLF'), and .gitattributes lets Git store LF. Run git add --renormalize on it"
        }
        elseif ($tree -ceq 'mixed' -or ($expected -and $tree -cin 'crlf', 'lf' -and $tree -cne $expected))
        {
            "${path}: the working copy has $($tree -ceq 'mixed' ? 'mixed line endings' : $tree.ToUpperInvariant())$($expected ? ", and .gitattributes says $($expected.ToUpperInvariant())" : ''). Delete it and run git checkout on it"
        }
    }

    return [string[]]@($problems)
}

Export-ModuleMember -Function Get-LineEndingProblem
