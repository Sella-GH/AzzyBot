# The rule echo of the workflow form: a run step in Bash or sh follows the same rule as a shell script.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckTools.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')
Import-Module (Join-Path $PSScriptRoot 'ShellScriptRule.psm1')

$script:Expression = [regex]::new('\$\{\{.*?\}\}', 'CultureInvariant, Singleline')

function Get-StepShell
{
    <#
    .SYNOPSIS
    The shell of a run step: its own one, that of its job or of the workflow, or the default of the runner.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [string]$StepPath
    )

    # A job can have the name steps itself
    $job = $StepPath -creplace '(?<=^(?:jobs/[^/]+|runs))/steps/.*\z', ''
    foreach ($path in "$StepPath/shell", "$job/defaults/run/shell", 'defaults/run/shell')
    {
        $shell = Get-WorkflowEntry -Document $Document -Path $path
        if ($shell -and $shell.Value)
        {
            return $shell.Value
        }
    }
    # The labels stand behind the key, in a list below it or below labels
    $runner = "^$([regex]::Escape("$job/runs-on"))(?:/|\z)"
    $labels = @($Document.Entry | Where-Object Path -CMatch $runner | ForEach-Object Value)

    return $labels -match 'windows' ? 'pwsh' : 'bash'
}

function Get-WorkflowShellFinding
{
    <#
    .SYNOPSIS
    The findings of the rule echo.
    .DESCRIPTION
    shfmt reads a script only when the word echo stands in it, because a process for every step would be slow.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document
    )

    foreach ($step in Get-WorkflowStep -Document $Document)
    {
        $run = Get-WorkflowEntry -Document $Document -Path "$($step.Path)/run"
        if (-not $run -or $run.Value -cnotmatch '\becho\b' -or
            (Get-StepShell -Document $Document -StepPath $step.Path) -cnotmatch '^(?<name>bash|sh)(?:\s|\z)')
        {
            continue
        }
        $script = @{
            Shfmt = Install-PinnedTool -Name shfmt
            Path = "run.$($Matches['name'])"
            # An expression is no shell, and a name of the same length keeps the columns
            ScriptText = $script:Expression.Replace(
                @(foreach ($line in $run.Text) { $line.Text }) -join "`n", { $args[0].Value -replace '[^\n]', '_' })
        }
        try
        {
            $findings = @(Find-ShellScriptFinding @script | Where-Object Rule -CEQ 'avoid-echo')
        }
        catch [System.Management.Automation.RuntimeException]
        {
            # Find-ShellScriptFinding throws a text when shfmt cannot read the script, and the finding shows it
            $message = "the check cannot read this script: $($_.Exception.Message)"
            New-WorkflowFinding -Rule 'echo' -Message $message -WorkflowEntry $run
            continue
        }
        foreach ($finding in $findings)
        {
            $index = $run.Text[$finding.Line - 1].Index
            New-WorkflowFinding -Rule 'echo' -Message $finding.Message -WorkflowEntry $run -Index $index
        }
    }
}

Export-ModuleMember -Function Get-WorkflowShellFinding
