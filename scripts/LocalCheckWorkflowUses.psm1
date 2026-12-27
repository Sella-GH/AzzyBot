# The rules of the workflow form about uses: the pin, the path of an own action and the token of a checkout.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowFinding.psm1')
Import-Module (Join-Path $PSScriptRoot 'LocalCheckWorkflowReader.psm1')

$script:PinnedAction = [regex]::new('^[A-Za-z0-9._-]+/[A-Za-z0-9._/-]+@[0-9a-f]{40}\z', 'CultureInvariant')
$script:PinnedImage = [regex]::new('^docker://[^@]+@sha256:[0-9a-f]{64}\z', 'CultureInvariant')
# A release, such as v1.2.3 or 2026.12.24.1, or the branch and the day of a commit in a repository without releases
$script:Version = [regex]::new(
    '^(?:v[0-9]+(?:\.[0-9]+)*|[0-9]+(?:\.[0-9]+)+)(?:-[0-9A-Za-z.-]+)?\z|^\S+ on [0-9]{4}-[0-9]{2}-[0-9]{2}\z',
    'CultureInvariant')

function Get-PinProblem
{
    <#
    .SYNOPSIS
    What is wrong with the pin of a uses: value, or nothing.
    .DESCRIPTION
    A path of the own repository, which starts with ./ or $/, has no pin.
    #>
    [OutputType([string])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Reference,

        [AllowEmptyString()]
        [string]$Comment = '',

        [AllowEmptyString()]
        [string]$Repository = ''
    )

    if ($Reference -cmatch '^[.$]/')
    {
        return
    }
    if ($Reference -cmatch '^docker://')
    {
        if (-not $script:PinnedImage.IsMatch($Reference))
        {
            "$Reference is not pinned to a digest"
        }
        return
    }
    if (-not $script:PinnedAction.IsMatch($Reference))
    {
        "$Reference is not pinned to a commit with 40 characters"
    }
    elseif (-not ($Repository -and $Reference -match "^$([regex]::Escape($Repository))/") -and
        -not $script:Version.IsMatch(($Comment -replace '\s*#\s*workflow-form:.*$', '')))
    {
        "$Reference needs its version in a comment, such as # v1.2.3, or # main on 2026-12-24 for an action without releases"
    }
}

function Get-WorkflowUsesFinding
{
    <#
    .SYNOPSIS
    The findings of the rules pin, own and credentials, and of form for a uses: that cannot be read.
    .OUTPUTS
    System.Management.Automation.PSCustomObject, as New-WorkflowFinding returns it.
    #>
    [OutputType([pscustomobject])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [AllowEmptyString()]
        [string]$Repository = ''
    )

    foreach ($entry in $Document.Entry)
    {
        if ($entry.Key -cne 'uses')
        {
            continue
        }
        if ($entry.InFlow -or $entry.Anchor -or $entry.Kind -cne 'Scalar' -or $entry.Value -cmatch '\s|^\z')
        {
            New-WorkflowUnreadFinding -Index $entry.Index
            continue
        }
        $reference = $entry.Value
        $comment = ''
        $null = $Document.Comment.TryGetValue($entry.Index, [ref]$comment)
        Get-PinProblem -Reference $reference -Comment "$comment" -Repository $Repository |
            ForEach-Object { New-WorkflowFinding -Rule 'pin' -Message $_ -WorkflowEntry $entry }
        if ($reference -cmatch '^\./')
        {
            $message = "$reference is read from the checkout, which need not be the commit that runs. Write `$/$($reference.Substring(2))"
            New-WorkflowFinding -Rule 'own' -Message $message -WorkflowEntry $entry
        }
        if ($reference -match '^actions/checkout@' -and
            -not (Test-CheckoutWithoutToken -Document $Document -StepPath $entry.Parent))
        {
            $message = 'the checkout keeps the token for the steps after it. Set persist-credentials: false'
            New-WorkflowFinding -Rule 'credentials' -Message $message -WorkflowEntry $entry
        }
    }
}

function Test-CheckoutWithoutToken
{
    <#
    .SYNOPSIS
    Whether a step says persist-credentials: false.
    #>
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$StepPath
    )

    $token = Get-WorkflowEntry -Document $Document -Path "$StepPath/with/persist-credentials"

    return $null -ne $token -and $token.Value -cmatch '^false\b'
}

Export-ModuleMember -Function Get-WorkflowUsesFinding
