#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckResult'

    $script:Commit = 'a' * 40

    function script:Save-Result
    {
        [CmdletBinding()]
        param([string]$Repository, [string]$Branch = 'feature')

        $ranAt = '2026-01-02T03:04:05.0000000+00:00'
        $result = @{
            Root = $Repository
            Branch = $Branch
            Base = 'main'
            MergeBase = $script:Commit
            Head = $script:Commit
            Versions = @('PowerShell 1')
            PartResults = @([pscustomobject]@{
                    name = 'build'
                    commit = $script:Commit
                    ranAt = $ranAt
                    steps = @(@{ step = 'Build'; status = 'PASS'; detail = '' })
                })
            FolderResults = @([pscustomobject]@{
                    name = 'tests/scripts/A'; system = 'linux'; commit = $script:Commit; ranAt = $ranAt
                })
        }
        Save-LocalCheckResult @result
    }
}

Describe 'Get-LocalCheckResultPath' {
    It 'is a file for each branch in the Git directory that the worktrees share' {
        $repository = New-Repository 'path'
        $worktree = "$repository-worktree"
        git -C $repository worktree add --quiet --detach $worktree 2> $null
        $path = Get-LocalCheckResultPath -Root $repository -Branch 'fix/a'
        $path.Replace('\', '/') | Should-MatchString '/\.git/local-check/results/[0-9a-f]{64}\.json\z'
        Get-LocalCheckResultPath -Root $worktree -Branch 'fix/a' | Should-BeString $path
        Get-LocalCheckResultPath -Root $repository -Branch 'fix/A' | Should-NotBeString $path -CaseSensitive
    }
}

Describe 'Get-LocalCheckVersion' {
    It 'names PowerShell, the system and git, and is the same each time' {
        $versions = Get-LocalCheckVersion -Root $TestDrive
        $versions[0] | Should-BeString "PowerShell $($PSVersionTable.PSVersion)"
        @($versions -like 'git git version *') | Should-BeCollection -Count 1
        Get-LocalCheckVersion -Root $TestDrive | Should-BeCollection $versions
    }

    It 'changes with the version of npm' {
        Mock -ModuleName LocalCheckResult Get-Command { [pscustomobject]@{ Source = "$Name" } }
        Mock -ModuleName LocalCheckResult Invoke-Process {
            [pscustomobject]@{ Lines = @($FilePath -like 'npm*' ? $script:Npm : '1.0.0') }
        }
        $script:Npm = '12.0.0'
        $before = Get-LocalCheckVersion -Root $TestDrive
        $script:Npm = '12.0.1'
        $after = Get-LocalCheckVersion -Root $TestDrive

        @($after | Where-Object { $_ -cnotin $before }) | Should-BeCollection @($IsWindows ? 'npm.cmd 12.0.1' : 'npm 12.0.1')
    }

    It 'leaves out a program that the machine does not have' {
        Mock -ModuleName LocalCheckResult Get-Command { }
        Get-LocalCheckVersion -Root $TestDrive | Should-BeCollection -Count 2
    }
}

Describe 'Get-LocalCheckResult' {
    BeforeEach {
        $script:Repository = New-Repository 'result'
        Save-Result $Repository
        $script:File = Get-LocalCheckResultPath -Root $Repository -Branch 'feature'
    }

    It 'reads what was saved, and nothing for a branch without results' {
        $result = Get-LocalCheckResult -Root $Repository -Branch 'feature'
        $result.head | Should-BeString $Commit
        $result.versions | Should-BeCollection @('PowerShell 1')
        @($result.parts)[0].ranAt | Should-HaveType ([System.DateTimeOffset])
        @(@($result.parts)[0].steps)[0].step | Should-BeString 'Build'
        @($result.folders)[0].system | Should-BeString 'linux'
        Get-LocalCheckResult -Root $Repository -Branch 'other' | Should-BeNull
    }

    It 'finds nothing in a file with the text <_>' -ForEach 'not json', '{ "form": 1 }', 'null', '', '[]', '"text"' {
        Set-Content -LiteralPath $File -Value $_
        Get-LocalCheckResult -Root $Repository -Branch 'feature' | Should-BeNull
    }

    It 'finds nothing in a file with <Case>' -ForEach @(
        @{ Case = 'another form'; Change = { $data.form = 2 } }
        @{ Case = 'the name of another branch'; Change = { $data.branch = 'other' } }
        @{ Case = 'an option in place of the commit'; Change = { $data.head = '--output=x' } }
        @{ Case = 'a part without its commit'; Change = { $data.parts[0].PSObject.Properties.Remove('commit') } }
        @{ Case = 'a part that is a text'; Change = { $data.parts = @('build') } }
        @{ Case = 'a failed step'; Change = { $data.parts[0].steps[0].status = 'FAIL' } }
        @{ Case = 'a folder whose time is no time'; Change = { $data.folders[0].ranAt = 'yesterday' } }
    ) {
        $data = Get-Content -Raw -LiteralPath $File | ConvertFrom-Json
        . $Change
        $data | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $File
        Get-LocalCheckResult -Root $Repository -Branch 'feature' | Should-BeNull
    }
}

Describe 'Remove-LocalCheckResult' {
    It 'deletes the results of the branch alone, and takes a branch without results' {
        $repository = New-Repository 'remove'
        Save-Result $repository
        Save-Result $repository 'other'
        Remove-LocalCheckResult -Root $repository -Branch 'feature'
        Remove-LocalCheckResult -Root $repository -Branch 'feature'
        Get-LocalCheckResult -Root $repository -Branch 'feature' | Should-BeNull
        Get-LocalCheckResult -Root $repository -Branch 'other' | Should-NotBeNull
    }

    It 'throws when another program holds the file' -Skip:(-not $IsWindows) {
        $repository = New-Repository 'remove'
        Save-Result $repository
        $file = [System.IO.File]::OpenRead((Get-LocalCheckResultPath -Root $repository -Branch 'feature'))
        try
        {
            { Remove-LocalCheckResult -Root $repository -Branch 'feature' } |
                Should-Throw -ExceptionType ([System.IO.IOException]) -ExceptionMessage '*the next run would trust them*'
        }
        finally
        {
            $file.Dispose()
        }
    }
}

Describe 'Save-LocalCheckResult' {
    It 'keeps the newest 50 files, and none of them is a stamp' {
        $repository = New-Repository 'save'
        $folder = Split-Path -Parent (Get-LocalCheckResultPath -Root $repository -Branch 'feature')
        $null = New-Item -ItemType Directory -Path $folder
        foreach ($i in 1..55)
        {
            # test-graph: allow-data - The results of other branches are in the Git directory.
            $old = Join-Path $folder "$i.json"
            Set-Content -LiteralPath $old -Value '{}'
            (Get-Item -LiteralPath $old).LastWriteTimeUtc = [System.TimeProvider]::System.GetUtcNow().AddDays(-$i).UtcDateTime
        }
        Save-Result $repository
        @(Get-ChildItem -LiteralPath $folder) | Should-BeCollection -Count 50
        Get-LocalCheckResult -Root $repository -Branch 'feature' | Should-NotBeNull
        @(Get-ChildItem -LiteralPath (Split-Path -Parent $folder) -File) | Should-BeCollection -Count 0
    }

    It 'warns and goes on when the file cannot be written' {
        $repository = New-Repository 'save'
        Set-RepositoryFile $repository '.git/local-check' 'a file in the place of the folder'
        $output = @(Save-Result $repository 3>&1)
        "$output" | Should-BeLikeString 'The results of this run were not saved*'
        Get-LocalCheckResult -Root $repository -Branch 'feature' | Should-BeNull
    }
}
