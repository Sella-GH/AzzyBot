#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot 'InvokeLocalCheckTestHelpers.ps1')
    $script:Command = Get-Command (Join-Path $script:Scripts 'Invoke-LocalCheck.ps1')
}

Describe 'The parameters of Invoke-LocalCheck.ps1' {
    It 'are the documented ones' {
        $own = $Command.Parameters.Keys |
            Where-Object { $_ -notin [System.Management.Automation.PSCmdlet]::CommonParameters }
        @($own | Sort-Object) | Should-BeCollection @('Base', 'Full', 'Part', 'PostStatus', 'Push', 'Strict')
    }

    It 'refuse -Push with -PostStatus' {
        { & $Command.Path -PostStatus -Push } | Should-Throw -FullyQualifiedErrorId 'AmbiguousParameterSet,Invoke-LocalCheck.ps1'
    }

    It 'take no list of parts with a space, which pwsh -File splits' {
        # The error ID and not the text, which PowerShell writes in the language of the machine
        { & $Command.Path -Part 'docs,' 'shell' } | Should-Throw -FullyQualifiedErrorId 'PositionalParameterNotFound,Invoke-LocalCheck.ps1'
    }
}

Describe 'A run of Invoke-LocalCheck.ps1' {
    It 'refuses a -Base that cannot name a branch before it runs a step' {
        $run = Invoke-Check (New-CheckRepository) @('-Base', 'a b')
        $run.ExitCode | Should-Be 1
        $run.Text | Should-BeLikeString "*Nothing was checked: -Base takes*not 'a b'.*"
        $run.Text | Should-NotBeLikeString '*==>*'
    }

    It 'refuses an unknown part before it runs a step' {
        $run = Invoke-Check (New-CheckRepository) @('-Part', 'auto,everything')
        $run.ExitCode | Should-Be 1
        $run.Text | Should-BeLikeString '*-Part takes the parts*'
        $run.Text | Should-NotBeLikeString '*==>*'
    }

    It 'refuses to push <Case> before it runs a step' -ForEach @(
        @{
            Case = 'the base branch'
            Prepare = { git -C $repository checkout --quiet main; git -C $repository merge --quiet feature }
            Message = 'main is the branch that the change is compared with'
        }
        @{ Case = 'a detached HEAD'; Prepare = { git -C $repository checkout --quiet --detach }; Message = 'HEAD is detached' }
    ) {
        $repository = New-CheckRepository
        . $Prepare
        $main = git -C $repository rev-parse origin/main
        $run = Invoke-Check $repository @('-Push')
        $run.ExitCode | Should-Be 1
        $run.Text | Should-BeLikeString "*Not pushed: $Message*"
        $run.Text | Should-NotBeLikeString '*==>*'
        @(git -C $repository ls-remote origin refs/heads/main)[0] | Should-BeLikeString "$main*"
    }

    It 'refuses to start from a folder of another repository, also with -PostStatus' {
        $repository = New-CheckRepository
        $other = New-Repository 'caller'
        foreach ($argument in @(), @('-PostStatus'))
        {
            $run = Invoke-Check $repository $argument $other
            $run.ExitCode | Should-Be 1
            $run.Text | Should-BeLikeString "*Nothing was checked: this script checks the repository *$(Split-Path -Leaf $repository), but the current folder belongs to *$(Split-Path -Leaf $other).*"
            $run.Text | Should-NotBeLikeString '*==>*'
        }
        (Invoke-Check $repository @() $repository).ExitCode | Should-Be 0
    }

    It 'reads its modules again in a second run of the same session' {
        $repository = New-CheckRepository
        $session = Join-Path $TestDrive 'session.ps1'
        # Between the two runs the general steps get one that fails
        Set-Content -LiteralPath $session -Value @'
param($Repository)
& "$Repository/scripts/Invoke-LocalCheck.ps1"
"first: $LASTEXITCODE"
Set-Content "$Repository/scripts/LocalCheckSteps.psm1" 'function Get-LocalCheckGeneralStep { param($Root) @{ Name = "New"; Action = { throw "it broke" } } }'
& "$Repository/scripts/Invoke-LocalCheck.ps1"
"second: $LASTEXITCODE"
'@
        $saved = $env:LOCAL_CHECK_ROOT
        $env:LOCAL_CHECK_ROOT = Join-Path $TestDrive 'storage'
        try
        {
            $text = (Invoke-ChildScript $session @($repository)).Line -join "`n"
        }
        finally
        {
            $env:LOCAL_CHECK_ROOT = $saved
        }
        $text | Should-BeLikeString '*first: 0*FAILED: 1 step(s): New.*second: 1*'
    }

    It 'runs a part that waits for its name next to those of the change' {
        $repository = New-CheckRepository
        (Invoke-Check $repository).Text | Should-NotBeLikeString '*==> Slow*'
        (Invoke-Check $repository @('-Part', 'auto,slow')).Text | Should-BeLikeString '*==> Own*==> Slow*'
    }
}
