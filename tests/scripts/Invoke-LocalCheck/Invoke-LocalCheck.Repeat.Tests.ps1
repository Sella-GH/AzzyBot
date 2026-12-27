#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'InvokeLocalCheckTestHelpers.ps1')

    # A repository whose parts one and two each pass while their file says so
    function script:New-PartRepository
    {
        [CmdletBinding()]
        [OutputType([string])]
        param()

        $repository = New-CheckRepository
        Set-RepositoryFile $repository 'scripts/LocalCheckProject.psm1' @'
function Get-LocalCheckProject
{
    return @{
        Name = 'entry'
        Part = @(@{ Name = 'one' }, @{ Name = 'two' })
        Path = @(@{ Pattern = 'one.txt', 'scripts/*'; Part = 'one' }, @{ Pattern = 'two.txt', 'scripts/*'; Part = 'two' }, @{ Pattern = 'keep.txt' })
        Step = @(
            @{ Name = 'Always'; Action = { [pscustomobject]@{ Status = 'PASS' } } }
            @{ Name = 'One'; Part = 'one'; Action = { [pscustomobject]@{ Status = (Get-Content -LiteralPath one.txt) } } }
            @{ Name = 'Two'; Part = 'two'; Action = { [pscustomobject]@{ Status = (Get-Content -LiteralPath two.txt) } } }
        )
    }
}
'@
        Set-RepositoryFile $repository 'one.txt' 'PASS'
        Set-RepositoryFile $repository 'two.txt' 'FAIL'
        git -C $repository add --all
        git -C $repository commit --quiet --message parts

        return $repository
    }
}

Describe 'A repeat of Invoke-LocalCheck.ps1' {
    It 'runs the corrected part alone, lists the kept one, writes the stamp and pushes' {
        $repository = New-PartRepository
        $first = git -C $repository rev-parse HEAD
        $failed = Invoke-Check $repository @('-Push')
        $failed.ExitCode | Should-Be 1
        $failed.Text | Should-BeLikeString '*Nothing is kept from an earlier run: the branch has no readable results*'
        $failed.Text | Should-BeLikeString '*==> One*==> Two*'

        Set-RepositoryFile $repository 'two.txt' 'PASS'
        git -C $repository commit --quiet --all --message fix
        $run = Invoke-Check $repository @('-Push')

        $run.ExitCode | Should-Be 0 -Because $run.Text
        $run.Text | Should-BeLikeString "*Parts: *two (the change*Kept from earlier runs, each with its commit: *one ($($first.Substring(0, 12)))*"
        $run.Text | Should-BeLikeString '*==> Always*==> Two*'
        $run.Text | Should-NotBeLikeString '*==> One*'
        $run.Text | Should-BeLikeString "*One * PASS * kept from $($first.Substring(0, 12))*"
        $run.Text | Should-NotBeLikeString '*does not cover*'
        Test-Pushed $repository | Should-BeTrue
        $head = git -C $repository rev-parse HEAD
        # test-graph: allow-data - The stamp is in the Git directory.
        $stamp = Get-Content -Raw -LiteralPath (Join-Path $repository ".git/local-check/$head.json") | ConvertFrom-Json
        $stamp.parts | Should-ContainCollection @('one', 'two')
        ($stamp.kept | Where-Object { $_.part -eq 'one' }).commit | Should-BeString $first
        $stamp.kept.part | Should-NotContainCollection 'two'
        @($stamp.steps.step) | Should-BeCollection @('One', 'Always', 'Two', 'Clean working tree')
    }

    It 'runs every part with -Full' {
        $repository = New-PartRepository
        $null = Invoke-Check $repository
        $run = Invoke-Check $repository @('-Full')
        $run.Text | Should-BeLikeString '*Nothing is kept from an earlier run: -Full was given.*==> One*==> Two*'
    }
}
