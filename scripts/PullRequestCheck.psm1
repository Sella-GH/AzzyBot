# The frame of the checks of the pull request text: the command line, the author that they skip, the commits of the pull request and the report.
# The rules of the checks are in docs/000-handbook/010-working-rules.md, docs/000-handbook/030-documentation.md and docs/000-handbook/040-commits-and-prs.md,
# and docs/500-operations/010-text-checks.md#the-checks-of-the-pull-request-text describes them.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'CheckConfiguration.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitBase.psm1')
Import-Module (Join-Path $PSScriptRoot 'GitCommand.psm1')

# Dependabot writes its own commits and text
$script:ExemptAuthor = 'dependabot[bot]'
$script:ToolErrorId = 'PullRequestCheckToolError'
# Text that stands for a reason without being one
$script:Filler = [regex]::new('^(?:tbd|todo|n/?a|none|nothing|what|why|reason)\z', 'IgnoreCase, CultureInvariant')
$script:Hint = [regex]::new('<[^>]*>', 'CultureInvariant')
$script:Edge = [regex]::new('^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+\z', 'CultureInvariant')

function New-PullRequestCheckError
{
    <#
    .SYNOPSIS
    The error that ends a check as a failure of the tool itself, for throw: the message is the whole report.
    #>
    [OutputType([System.Management.Automation.ErrorRecord])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Message,

        [System.Exception]$InnerException
    )

    return [System.Management.Automation.ErrorRecord]::new(
        [System.Exception]::new($Message, $InnerException), $script:ToolErrorId,
        [System.Management.Automation.ErrorCategory]::InvalidArgument, $null)
}

function Read-PullRequestCheckArgument
{
    <#
    .SYNOPSIS
    What the pull request is, from the flags and the environment variables PR_TITLE, PR_BODY, PR_AUTHOR, PR_NUMBER and PR_CHECK_ROOT.
    .DESCRIPTION
    A flag wins over its variable.
    The flags are --base, --head, --root, --title, --body, --body-file, --author and --number, each with a value.
    --body-file reads the text from a UTF-8 file, which is easier than a multi-line argument.
    The root is the PowerShell location when neither --root nor PR_CHECK_ROOT names one, and a relative path is read from that location.
    An unknown flag, a flag without a value and a commit that is empty or starts with a dash throw the error of New-PullRequestCheckError.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Base, Head, Root, Title, Body, Author and Number.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [string[]]$ArgumentList = @(),

        [System.Collections.IDictionary]$Environment = [System.Environment]::GetEnvironmentVariables()
    )

    $root = "$($Environment['PR_CHECK_ROOT'])"
    $arguments = [pscustomobject]@{
        Base = $null
        Head = $null
        Root = $(if ($root) { $root } else { (Get-Location).ProviderPath })
        Title = "$($Environment['PR_TITLE'])"
        Body = "$($Environment['PR_BODY'])"
        Author = "$($Environment['PR_AUTHOR'])"
        Number = "$($Environment['PR_NUMBER'])"
    }

    for ($i = 0; $i -lt $ArgumentList.Count; $i++)
    {
        $flag = $ArgumentList[$i]
        $property = switch -CaseSensitive -Exact ($flag)
        {
            '--base' { 'Base' }
            '--head' { 'Head' }
            '--root' { 'Root' }
            '--title' { 'Title' }
            '--body' { 'Body' }
            '--body-file' { 'Body' }
            '--author' { 'Author' }
            '--number' { 'Number' }
            default { throw (New-PullRequestCheckError "Unknown argument: $flag") }
        }
        if ($i + 1 -ge $ArgumentList.Count)
        {
            throw (New-PullRequestCheckError "$flag needs a value.")
        }
        $value = $ArgumentList[++$i]
        if ($flag -ceq '--body-file')
        {
            $value = [System.IO.File]::ReadAllText(
                $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($value),
                [System.Text.UTF8Encoding]::new($false))
        }
        $arguments.$property = $value
    }

    foreach ($commit in @($arguments.Base, $arguments.Head))
    {
        if ($null -ne $commit -and ($commit -eq '' -or $commit -cmatch '^-'))
        {
            throw (New-PullRequestCheckError "Invalid commit '$commit'.")
        }
    }
    $arguments.Root = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($arguments.Root)

    return $arguments
}

function Test-PullRequestCheckExempt
{
    <#
    .SYNOPSIS
    True for an author whose pull requests a check does not look at: dependabot[bot] and the given bots, in any letter case.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Author = '',

        [AllowEmptyCollection()]
        [string[]]$Bot = @()
    )

    return @($script:ExemptAuthor) + $Bot -contains $Author.Trim()
}

function Invoke-PullRequestCheckGit
{
    <#
    .SYNOPSIS
    Runs git in the repository and returns its standard output unchanged, or throws the error of New-PullRequestCheckError when git fails.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string[]]$ArgumentList
    )

    $command = "git $($ArgumentList -join ' ')"
    try
    {
        $result = Invoke-Git -Path $Root -ArgumentList $ArgumentList -OnFailure Result
    }
    catch
    {
        throw (New-PullRequestCheckError "$command failed: $($_.Exception.Message)" -InnerException $_.Exception)
    }
    if ($result.ExitCode -ne 0)
    {
        $reason = if ($result.Error.Trim()) { $result.Error.Trim() } else { "exit code $($result.ExitCode)" }
        throw (New-PullRequestCheckError "$command failed: $reason")
    }

    return $result.Output
}

function Resolve-PullRequestCheckRange
{
    <#
    .SYNOPSIS
    The two commits of the range base..head of the pull request.
    .DESCRIPTION
    The head defaults to HEAD, and the base to the merge base of the head with origin/main, or with the local main in a repository without a remote.
    A root that is no repository and a commit that does not exist throw the error of New-PullRequestCheckError.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Base and Head.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$CheckArgument
    )

    $null = Invoke-PullRequestCheckGit -Root $CheckArgument.Root -ArgumentList @('rev-parse', '--git-dir')
    $head = if ($CheckArgument.Head) { $CheckArgument.Head } else { 'HEAD' }
    $base = $CheckArgument.Base
    if (-not $base)
    {
        $main = (Resolve-GitBase -Path $CheckArgument.Root -Base 'main').Ref
        try
        {
            $base = (Invoke-PullRequestCheckGit -Root $CheckArgument.Root -ArgumentList @(
                    'merge-base', $main, $head)).Trim()
        }
        catch
        {
            $message = "Cannot find the merge base with $main. Pass --base. $($_.Exception.Message)"
            throw (New-PullRequestCheckError $message -InnerException $_.Exception)
        }
    }
    foreach ($commit in @($base, $head))
    {
        $null = Invoke-PullRequestCheckGit -Root $CheckArgument.Root -ArgumentList @('rev-parse', '--verify', "$commit^{commit}")
    }

    return [pscustomobject]@{ Base = $base; Head = $head }
}

function ConvertFrom-PullRequestCheckNameStatus
{
    <#
    .SYNOPSIS
    The entries of the output of git diff --name-status -M -z.
    .DESCRIPTION
    A rename or a copy has two paths, the old and the new one, and every other change one.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with Status, the letter of the change, and Path, the paths of the entry.
    #>
    [OutputType([pscustomobject[]])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Output
    )

    $parts = $Output.Split([char]0)
    $i = 0
    while ($i -lt $parts.Count -and $parts[$i] -ne '')
    {
        $status = "$($parts[$i][0])"
        $count = if ($status -ceq 'R' -or $status -ceq 'C') { 2 } else { 1 }
        [pscustomobject]@{ Status = $status; Path = [string[]]@($parts | Select-Object -Skip ($i + 1) -First $count) }
        $i += 1 + $count
    }
}

function Test-PullRequestCheckText
{
    <#
    .SYNOPSIS
    True when something is left of a text after the <hints> of a template and the punctuation around it, and that is no filler.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $rest = $script:Edge.Replace($script:Hint.Replace($Text, ''), '')

    return $rest -ne '' -and -not $script:Filler.IsMatch($rest)
}

function Format-PullRequestCheckQuote
{
    <#
    .SYNOPSIS
    A line of the pull request text for a finding, cut to 160 characters.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    if ($Text.Length -gt 160)
    {
        return "$($Text.Substring(0, 157))..."
    }
    return $Text
}

function Invoke-PullRequestCheck
{
    <#
    .SYNOPSIS
    Runs a check of the pull request text and returns how it ended with its report.
    .DESCRIPTION
    Reads the arguments, skips a pull request of dependabot[bot] or of a bot that the configuration exempts from the check with this name, and otherwise calls ScriptBlock with the arguments, which returns the findings as objects with Where and Message.
    The report is one line per finding, "<name>: <where>: <message>", and the count of the findings.
    The exit code is 0 without a finding and 1 with findings.
    A failure of the tool is the line "<name>: failed: <message>" and the exit code 2, and an error that New-PullRequestCheckError did not make also leaves its stack trace for the standard error.
    .OUTPUTS
    System.Management.Automation.PSCustomObject with ExitCode, Output, the report lines, and Error, the lines for the standard error.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [AllowEmptyCollection()]
        [string[]]$ArgumentList = @(),

        [System.Collections.IDictionary]$Environment = [System.Environment]::GetEnvironmentVariables(),

        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock
    )

    $output = [System.Collections.Generic.List[string]]::new()
    $errors = [System.Collections.Generic.List[string]]::new()
    try
    {
        $arguments = Read-PullRequestCheckArgument -ArgumentList $ArgumentList -Environment $Environment
        $findings = @()
        $exempt = (Get-CheckConfiguration -Root $arguments.Root).PullRequest.Exempt
        $bots = [string[]]@('*', $Name | Where-Object { $exempt.ContainsKey($_) } | ForEach-Object { $exempt[$_] })
        if (Test-PullRequestCheckExempt -Author $arguments.Author -Bot $bots)
        {
            $output.Add("${Name}: the pull request is by $($arguments.Author), nothing to check.")
        }
        else
        {
            $findings = @(& $ScriptBlock $arguments)
        }
        foreach ($finding in $findings)
        {
            $output.Add("${Name}: $($finding.Where): $($finding.Message)")
        }
        $output.Add("${Name}: $($findings.Count) finding(s).")
        $code = if ($findings.Count -gt 0) { 1 } else { 0 }
    }
    catch
    {
        # Every error ends as the exit code 2, a pattern that runs out of time included, so that a check that broke never passes
        if ($_.FullyQualifiedErrorId -ne $script:ToolErrorId)
        {
            $errors.Add("$($_.Exception.GetType().FullName): $($_.Exception.Message)")
            $errors.Add($_.ScriptStackTrace)
        }
        $output.Add("${Name}: failed: $($_.Exception.Message)")
        $code = 2
    }

    return [pscustomobject]@{ ExitCode = $code; Output = $output.ToArray(); Error = $errors.ToArray() }
}

function Write-PullRequestCheckResult
{
    <#
    .SYNOPSIS
    Writes the result of Invoke-PullRequestCheck for the command line, the report to the standard output and the rest to the standard error, and returns the exit code.
    #>
    [OutputType([int])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Result
    )

    foreach ($line in $Result.Error)
    {
        [Console]::Error.WriteLine($line)
    }
    foreach ($line in $Result.Output)
    {
        Write-Host $line
    }

    return $Result.ExitCode
}

Export-ModuleMember -Function New-PullRequestCheckError, Read-PullRequestCheckArgument, Test-PullRequestCheckExempt,
Invoke-PullRequestCheckGit, Resolve-PullRequestCheckRange, ConvertFrom-PullRequestCheckNameStatus,
Test-PullRequestCheckText, Format-PullRequestCheckQuote, Invoke-PullRequestCheck, Write-PullRequestCheckResult
