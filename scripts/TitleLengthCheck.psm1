# The title length check: the title of a pull request is the subject of the squash commit on main, which GitHub ends with " (#<number>)", so the subject fits 72 characters only when the title is shorter than that.
# The rule is in docs/000-handbook/040-commits-and-prs.md, and scripts/Test-TitleLength.ps1 is the command line.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'PullRequestCheck.psm1')

$script:Name = 'title-length-check'
$script:SubjectLimit = 72
$script:Number = [regex]::new('^[1-9][0-9]*\z')

function Get-TitleLengthMaximum
{
    <#
    .SYNOPSIS
    The longest title whose squash subject, with its " (#<number>)", fits the limit of 72 characters.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Number
    )

    return $script:SubjectLimit - " (#$Number)".Length
}

function Find-TitleLengthProblem
{
    <#
    .SYNOPSIS
    The findings of a title: none when it fits, else one.
    .DESCRIPTION
    The title is counted in code points without the white space around it, as the reader sees it.
    A number that is missing or is no positive number throws the error of New-PullRequestCheckError.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Where and Message.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Title = '',

        [AllowEmptyString()]
        [string]$Number = ''
    )

    if (-not $script:Number.IsMatch($Number))
    {
        throw (New-PullRequestCheckError 'The pull request number is missing or not a number. Pass --number.')
    }
    $length = @($Title.Trim().EnumerateRunes()).Count
    $maximum = Get-TitleLengthMaximum -Number $Number
    if ($length -le $maximum)
    {
        return
    }

    return [pscustomobject]@{ Where = 'pull request title'; Message = "the title has $length characters, but at most $maximum fit before the ' (#$Number)' of the squash commit. Shorten it (docs/000-handbook/040-commits-and-prs.md)" }
}

function Invoke-TitleLengthCheck
{
    <#
    .SYNOPSIS
    The title length check with the flags of scripts/Test-TitleLength.ps1, run through Invoke-PullRequestCheck.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with ExitCode, Output and Error, the report lines and the lines for the standard error.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [string[]]$ArgumentList = @(),

        [System.Collections.IDictionary]$Environment = [System.Environment]::GetEnvironmentVariables()
    )

    $check = @{ Name = $script:Name; ArgumentList = $ArgumentList; Environment = $Environment }
    return Invoke-PullRequestCheck @check -ScriptBlock {
        param($CheckArgument)
        Find-TitleLengthProblem -Title $CheckArgument.Title -Number $CheckArgument.Number
    }
}

Export-ModuleMember -Function Get-TitleLengthMaximum, Find-TitleLengthProblem, Invoke-TitleLengthCheck
