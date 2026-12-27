# The workflows and actions that the tests of the rules of the workflow form share. Dot-source it after TestHelpers.ps1, and import LocalCheckWorkflowForm.

function script:New-FormWorkflow
{
    <#
    .SYNOPSIS
    The lines of a workflow that breaks no rule, around the given events, top keys, job keys and steps.
    .DESCRIPTION
    With the defaults jobs stands in line 5, the job in line 6, its keys from line 10 and the first step in line 11.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [string[]]$Step = '      - run: a',

        [string[]]$On = 'on: push',

        [string[]]$Head = @(),

        [string[]]$Job = @()
    )

    return @('name: A') + $On + @('permissions: {}', 'concurrency: { group: a, cancel-in-progress: true }') + $Head +
    @('jobs:', '  build:', '    name: Build', '    runs-on: ubuntu-slim', '    timeout-minutes: 5') + $Job + @('    steps:') + $Step
}

function script:New-FormAction
{
    <#
    .SYNOPSIS
    The lines of an action around its steps, the first of which stands in line 5.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([string[]]$Step)

    return @('name: A', 'runs:', '  using: composite', '  steps:') + $Step
}

function script:Get-FormProblem
{
    <#
    .SYNOPSIS
    The findings of one file with these lines, each without its path.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string[]]$Line, [string]$Path = '.github/workflows/a.yml', [string[]]$Publish = @())

    Set-RepositoryFile $TestDrive $Path $Line

    return Get-WorkflowFormProblem -Root $TestDrive -Paths $Path -Publish $Publish | ForEach-Object { $_.Replace("${Path}:", '') }
}
