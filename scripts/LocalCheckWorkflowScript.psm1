# The rules of the workflow form about the conditions, the expressions and the scripts of a workflow or an action.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowExpression.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')

$script:Always = [regex]::new('(?<![\w.-])always\s*\(\s*\)', 'IgnoreCase, CultureInvariant')
$script:Actor = [regex]::new('(?<![\w.-])github\.actor(?![\w-])', 'IgnoreCase, CultureInvariant')
# The first line of a value of several lines is name<<DELIMITER inside a quoted text. Without the quotes it is a here-document.
$script:Delimiter = [regex]::new(
    '(?:["'']|\\n|`n)(?:[A-Za-z_][A-Za-z0-9_-]*|\$\{?[A-Za-z_][A-Za-z0-9_:]*\}?|\$\([^)]*\)|\{[^{}]*\}|%s)<<(?![<\s=])',
    'CultureInvariant')

function Get-ConditionFinding
{
    <#
    .SYNOPSIS
    The findings of the rules always and actor.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        [switch]$CanBeCancelled
    )

    foreach ($expression in Get-WorkflowExpression -WorkflowEntry $WorkflowEntry -Condition)
    {
        $code = Get-ExpressionCode -Body $expression.Body
        if ($CanBeCancelled -and $script:Always.IsMatch($code))
        {
            $message = 'always() also runs when the run is cancelled. Write !cancelled()'
            New-WorkflowFinding -Rule 'always' -Message $message -WorkflowEntry $WorkflowEntry -Index $expression.Index
        }
        if ($script:Actor.IsMatch($code))
        {
            $message = 'github.actor is who started this run, which a run again changes. Write github.event.pull_request.user.login'
            New-WorkflowFinding -Rule 'actor' -Message $message -WorkflowEntry $WorkflowEntry -Index $expression.Index
        }
    }
}

function Get-ScriptFinding
{
    <#
    .SYNOPSIS
    The findings of the rules expression and delimiter for the script of a step.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$WorkflowEntry,

        [switch]$Shell
    )

    foreach ($line in $WorkflowEntry.Text)
    {
        if ($line.Text.IndexOf('${{', [System.StringComparison]::Ordinal) -ge 0)
        {
            $message = 'the text of an expression becomes code. Give the value to the step through env: and read the variable'
            New-WorkflowFinding -Rule 'expression' -Message $message -WorkflowEntry $WorkflowEntry -Index $line.Index
        }
    }
    if (-not $Shell -or $WorkflowEntry.Value -notmatch '\bGITHUB_(?:OUTPUT|ENV)\b')
    {
        return
    }
    foreach ($line in $WorkflowEntry.Text)
    {
        if ($line.Text -cnotmatch '^\s*#' -and $script:Delimiter.IsMatch($line.Text))
        {
            $message = 'text from outside can end a value of several lines and set further ones. ' +
            'Write the value to a file and give the next step its path'
            New-WorkflowFinding -Rule 'delimiter' -Message $message -WorkflowEntry $WorkflowEntry -Index $line.Index
        }
    }
}

function Get-WorkflowScriptFinding
{
    <#
    .SYNOPSIS
    The findings of the rules always, actor, choice, expression and delimiter.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    $conditions = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($job in Get-WorkflowJob -Document $Document)
    {
        $condition = Get-WorkflowEntry -Document $Document -Path "$($job.Path)/if"
        if ($condition)
        {
            $null = $conditions.Add($condition.Path)
            # A job without needs has nothing to run after, so always() changes only what a cancel does
            $alone = -not (Get-WorkflowEntry -Document $Document -Path "$($job.Path)/needs")
            Get-ConditionFinding -WorkflowEntry $condition -CanBeCancelled:$alone
        }
    }
    foreach ($step in Get-WorkflowStep -Document $Document)
    {
        $condition = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/if"
        if ($condition)
        {
            $null = $conditions.Add($condition.Path)
            Get-ConditionFinding -WorkflowEntry $condition -CanBeCancelled
        }
        $run = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/run"
        if ($run)
        {
            Get-ScriptFinding -WorkflowEntry $run -Shell
        }
        $uses = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/uses"
        $script = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/with/script"
        if ($script -and $uses -and $uses.Value -match '^actions/github-script@')
        {
            Get-ScriptFinding -WorkflowEntry $script
        }
    }

    foreach ($entry in $Document.Entry)
    {
        if ($entry.Kind -cnotin 'Scalar', 'Block' -or $conditions.Contains($entry.Path) -or
            $entry.Value.IndexOf('${{', [System.StringComparison]::Ordinal) -lt 0)
        {
            continue
        }
        foreach ($expression in Get-WorkflowExpression -WorkflowEntry $entry)
        {
            if (Test-WorkflowChoice -Body $expression.Body)
            {
                $message = 'condition && value || fallback gives the fallback for an empty value too. ' +
                'Write case(condition, value, fallback)'
                New-WorkflowFinding -Rule 'choice' -Message $message -WorkflowEntry $entry -Index $expression.Index
            }
        }
    }
}

Export-ModuleMember -Function Get-WorkflowScriptFinding
