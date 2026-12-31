# Whether a workflow of a repository starts for a pull request, so that nobody waits for a check run that never comes.
# LocalCheckWorkflowReader.psm1 reads the files, and PullRequestReady.psm1 asks when the head has no check run.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'GhCommand.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')

# The events whose runs GitHub puts on the head of a pull request without being asked
$script:StartingEvent = @('push', 'pull_request', 'pull_request_target')

# The commit is asked for on its own, because GitHub answers null for a missing folder and for a missing commit alike.
# pull_request takes its files from the merge of the head with the base, and pull_request_target from HEAD, the default branch.
$script:Query = @'
query($owner: String!, $name: String!, $commit: GitObjectID!, $head: String!, $base: String!) {
  repository(owner: $owner, name: $name) {
    commit: object(oid: $commit) { oid }
    head: object(expression: $head) { ...files }
    base: object(expression: $base) { ...files }
    default: object(expression: "HEAD:.github/workflows") { ...files }
  }
}
fragment files on Tree {
  entries { name object { ... on Blob { text isTruncated } } }
}
'@

function Test-WorkflowStart
{
    [CmdletBinding()]
    [OutputType([bool])]
    param([string]$Name, [AllowNull()] [pscustomobject]$Blob)

    # What cannot be read may start for the pull request
    if ($null -eq $Blob -or $null -eq $Blob.text -or $Blob.isTruncated)
    {
        return $true
    }
    $document = Read-WorkflowDocument -Lines ($Blob.text -split '\r?\n') -Path ".github/workflows/$Name"
    $names = @(foreach ($start in Get-WorkflowEvent -Document $document) { $start.Name })
    # The reader leaves an alias, an anchor and a merge key as they are written, and none of them is the name of an event
    $starting = @($names | Where-Object { $_ -cnotmatch '\A[a-z_]+\z' -or $_ -cin $script:StartingEvent })

    return $document.Unread.Count -gt 0 -or $names.Count -eq 0 -or $starting.Count -gt 0
}

function Test-PullRequestWorkflow
{
    <#
    .SYNOPSIS
    Whether a workflow file starts for a pull request, on its head, on its base or on the default branch.
    .DESCRIPTION
    A file whose events cannot be read counts as one that starts, and so does each push, whatever its filters say.
    Throws when GitHub does not know the commit.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Repository,

        [Parameter(Mandatory)]
        [string]$Commit,

        # The name of the branch that the pull request goes into
        [Parameter(Mandatory)]
        [string]$BaseBranch,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $owner, $name = $Repository -split '/', 2
    $arguments = @(
        'api', 'graphql', '-f', "owner=$owner", '-f', "name=$name", '-f', "commit=$Commit"
        '-f', "head=${Commit}:.github/workflows", '-f', "base=refs/heads/${BaseBranch}:.github/workflows"
        '-f', "query=$script:Query"
    )
    $answer = ConvertFrom-Json -InputObject (Invoke-GhOrThrow -Path $Path -ArgumentList $arguments)
    $found = $answer.data.repository
    if ($null -eq $found.commit)
    {
        throw [System.InvalidOperationException]::new("GitHub does not know the commit $Commit of $Repository.")
    }

    foreach ($tree in @($found.head, $found.base, $found.default | Where-Object { $null -ne $_ }))
    {
        foreach ($file in $tree.entries)
        {
            if ($file.name -match '\.ya?ml\z' -and (Test-WorkflowStart -Name $file.name -Blob $file.object))
            {
                return $true
            }
        }
    }

    return $false
}

Export-ModuleMember -Function Test-PullRequestWorkflow
