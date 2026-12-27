#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'WorkflowPin'

    $script:Commit = 'a' * 40
    $script:Other = 'b' * 40
    $script:Advisory = 'https://github.com/advisories/GHSA-aaaa-bbbb-cccc'
    $script:Exception = [pscustomobject]@{ Address = $script:Advisory; Reason = 'a'; Date = '2026-12-25' }

    function script:New-Pin
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([string]$Version = 'v1.2.3', [string]$Place = 'ci.yml:1')

        return [pscustomobject]@{ Repository = 'owner/name'; Commit = $script:Commit; Version = $Version; Place = $Place }
    }

    # What GitHub says to each address. An address without an answer is one that GitHub does not know.
    function script:Set-Answer
    {
        [CmdletBinding()]
        param([hashtable]$Answer)

        $script:Answers = $Answer
        Mock -ModuleName WorkflowPin Find-Gh { 'gh' }
        Mock -ModuleName WorkflowPin Invoke-Gh {
            $known = $Answers.ContainsKey($ArgumentList[1])
            [pscustomobject]@{
                ExitCode = $known ? 0 : 1
                Output = $known ? $Answers[$ArgumentList[1]] : ''
                Error = $known ? '' : 'gh: Not Found (HTTP 404)'
            }
        }
    }
}

Describe 'Get-WorkflowPin' {
    BeforeAll {
        $script:Repository = New-Repository 'pins' @{
            '.github/workflows/ci.yml' = @(
                "uses: owner/name@$Commit # v1.2.3"
                "uses: owner/name/sub/folder@$Commit # v1.2.3 # workflow-form: allow-pin - why"
                'uses: owner/name@v1'
                "uses: own/repository/.github/workflows/a.yml@$Commit"
                'uses: $/.github/actions/a'
            )
            'skeletons/.github/actions/a/action.yml' = "uses: other/name@$Commit # main on 2026-12-24"
            'docs/ci.yml' = "uses: not/read@$Commit # v1"
        }
        git -C $Repository remote add origin https://github.com/own/repository.git
    }

    It 'reads the pins of every folder .github and leaves out those of the repository itself' {
        $pins = @(Get-WorkflowPin -Root $Repository | Sort-Object -Property Place)
        $pins.Place | Should-BeCollection @(
            '.github/workflows/ci.yml:1', '.github/workflows/ci.yml:2', 'skeletons/.github/actions/a/action.yml:1')
        $pins.Version | Should-BeCollection @('v1.2.3', 'v1.2.3', 'main on 2026-12-24')
        $pins.Repository | Should-BeCollection @('owner/name', 'owner/name', 'other/name')
        $pins.Commit | Should-BeCollection @($Commit, $Commit, $Commit)
    }

    It 'reads a commit instead of the working copy' {
        $file = Join-Path $Repository 'skeletons/.github/actions/a/action.yml'
        $text = [System.IO.File]::ReadAllText($file)
        [System.IO.File]::Delete($file)
        try
        {
            @(Get-WorkflowPin -Root $Repository).Count | Should-Be 2
            @(Get-WorkflowPin -Root $Repository -Commit HEAD).Count | Should-Be 3
        }
        finally
        {
            [System.IO.File]::WriteAllText($file, $text)
        }
    }
}

Describe 'Select-ChangedWorkflowPin' {
    It 'takes a new version or commit and leaves a moved pin' {
        $known = New-Pin
        $moved = New-Pin -Place 'other.yml:9'
        $renamed = New-Pin -Version 'v1.2.4'
        @(Select-ChangedWorkflowPin -WorkflowPin $moved, $renamed -KnownPin $known).Version | Should-BeCollection @('v1.2.4')
        @(Select-ChangedWorkflowPin -WorkflowPin $moved -KnownPin @()).Count | Should-Be 1
        @(Select-ChangedWorkflowPin -WorkflowPin @() -KnownPin $known).Count | Should-Be 0
    }
}

Describe 'Get-WorkflowPinProblem' {
    It 'passes a tag of the commit and asks each question once for two places' {
        Set-Answer @{
            'repos/owner/name/commits/refs/tags/v1.2.3' = $Commit
            'advisories?ecosystem=actions&per_page=100&affects=owner/name@1.2.3' = '[]'
        }
        Get-WorkflowPinProblem -Root $Root -WorkflowPin (New-Pin), (New-Pin -Place 'b.yml:2') | Should-BeCollection @()
        Should-Invoke Invoke-Gh -ModuleName WorkflowPin -Times 2 -Exactly
    }

    It 'names <Case>' -ForEach @(
        @{ Case = 'a tag that does not exist'; Answer = @{}; Message = 'owner/name has no tag v1.2.3.*' }
        @{
            Case = 'a tag of another commit'
            Answer = @{ 'repos/owner/name/commits/refs/tags/v1.2.3' = 'b' * 40 }
            Message = "the tag v1.2.3 of owner/name is the commit $('b' * 40)*"
        }
    ) {
        Set-Answer $Answer
        $problems = @(Get-WorkflowPinProblem -Root $Root -WorkflowPin (New-Pin), (New-Pin -Place 'b.yml:2'))
        $problems.Count | Should-Be 2
        $problems[0] | Should-BeLikeString "ci.yml:1: $Message"
        $problems[1] | Should-BeLikeString "b.yml:2: $Message"
    }

    It 'judges a branch: <Case>' -ForEach @(
        @{ Case = 'the default one with the commit'; Default = 'main'; Releases = '0'; Status = 'behind'; Message = $null }
        @{ Case = 'its newest commit'; Default = 'main'; Releases = '0'; Status = 'identical'; Message = $null }
        @{ Case = 'another branch'; Default = 'trunk'; Releases = '0'; Status = 'behind'; Message = '*main is not the default branch*' }
        @{ Case = 'an action with releases'; Default = 'main'; Releases = '1'; Status = 'behind'; Message = '*has releases*' }
        @{ Case = 'the commit of a fork'; Default = 'main'; Releases = '0'; Status = 'diverged'; Message = '*is not on the branch main*' }
        @{ Case = 'a commit that is ahead'; Default = 'main'; Releases = '0'; Status = 'ahead'; Message = '*is not on the branch main*' }
    ) {
        Set-Answer @{
            'repos/owner/name' = $Default
            'repos/owner/name/releases?per_page=1' = $Releases
            "repos/owner/name/compare/main...$Commit" = $Status
            'advisories?ecosystem=actions&per_page=100&affects=owner/name' = '[]'
        }
        $problems = @(Get-WorkflowPinProblem -Root $Root -WorkflowPin (New-Pin -Version 'main on 2026-12-24'))
        if ($Message)
        {
            $problems.Count | Should-Be 1
            $problems[0] | Should-BeLikeString $Message
        }
        else
        {
            $problems | Should-BeCollection @()
        }
    }

    Context 'With an advisory' {
        BeforeEach {
            Set-Answer @{
                'repos/owner/name/commits/refs/tags/v1.2.3' = $Commit
                'advisories?ecosystem=actions&per_page=100&affects=owner/name@1.2.3' =
                '[{"address":"' + $Advisory + '","severity":"high","fixed":["1.2.4"]}]'
            }
        }

        It 'names its address, its level and the fix' {
            Get-WorkflowPinProblem -Root $Root -WorkflowPin (New-Pin) |
                Should-BeString "ci.yml:1: owner/name v1.2.3 has the advisory $Advisory (high, fixed in 1.2.4)"
        }

        It 'passes one that the project accepts' {
            Get-WorkflowPinProblem -Root $Root -WorkflowPin (New-Pin) -Accepted $Exception -Complete | Should-BeCollection @()
        }

        It 'names an exception that no pin needs only when it knows every pin' {
            $unused = [pscustomobject]@{ Address = "$Advisory-old"; Reason = 'a'; Date = '2026-12-25' }
            $question = @{ Root = $Root; WorkflowPin = New-Pin; Accepted = $Exception, $unused }
            Get-WorkflowPinProblem @question | Should-BeCollection @()
            Get-WorkflowPinProblem @question -Complete | Should-BeLikeString "scripts/checks.json: *$Advisory-old any more"
        }
    }

    It 'throws when gh <Case>' -ForEach @(
        @{ Case = 'has no login'; Path = 'gh'; Message = '*needs the network and a login*' }
        @{ Case = 'is missing'; Path = $null; Message = '*gh is not installed*' }
    ) {
        Mock -ModuleName WorkflowPin Find-Gh { $Path }
        Mock -ModuleName WorkflowPin Invoke-Gh { [pscustomobject]@{ ExitCode = 4; Output = ''; Error = 'run gh auth login' } }
        { Get-WorkflowPinProblem -Root $Root -WorkflowPin (New-Pin) } |
            Should-Throw -ExceptionType ([System.InvalidOperationException]) -ExceptionMessage $Message
    }
}
