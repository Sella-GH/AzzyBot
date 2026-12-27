#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowForm'

    $script:Sha = 'a' * 40
    $script:Workflow = '.github/workflows/a.yml'

    # The problems of one file with these lines, without the path
    function script:Get-Problem
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$Line, [string]$Path = $script:Workflow, [string]$Repository = '')

        Set-RepositoryFile $TestDrive $Path ($Line -join "`n")

        # The fixtures here leave out what the rules name and queue ask for, which the tests of their modules cover
        return Get-WorkflowFormProblem -Root $TestDrive -Paths $Path -Repository $Repository |
            Where-Object { $_ -cnotmatch ': (?:name|queue): ' } |
            ForEach-Object { $_.Substring($Path.Length + 1) }
    }

    # A workflow with the whole head around the lines of its steps
    function script:New-Workflow
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$Step)

        return @(
            'on: push', 'permissions: {}', 'concurrency:', '  group: a', 'jobs:', '  build:',
            '    runs-on: ubuntu-slim', '    timeout-minutes: 5', '    steps:'
        ) + $Step
    }
}

Describe 'Get-WorkflowFormProblem' {
    Context 'for a pin' {
        It 'passes <Line>' -ForEach @(
            @{ Line = "- uses: owner/name@$('a' * 40) # v1.2.3" }
            @{ Line = "- uses: owner/name/sub/folder@$('a' * 40) # v4" }
            @{ Line = "- uses: 'owner/name@$('a' * 40)' # 6.1.0" }
            @{ Line = "- uses: owner/name@$('a' * 40) # 2026.12.24.1" }
            @{ Line = "- uses: owner/name@$('a' * 40) # v2.0.0-rc.1" }
            @{ Line = "- uses: owner/name@$('a' * 40) # main on 2026-12-24" }
            @{ Line = '- uses: $/.github/actions/build' }
            @{ Line = "- uses: docker://alpine@sha256:$('b' * 64)" }
            @{ Line = '# uses: owner/name@v1' }
            @{ Line = '# - { uses: owner/name@v1 }' }
            @{ Line = '- run: a # as in { uses: b }' }
            @{ Line = '- run: printf "{ a, uses }"' }
        ) {
            Get-Problem (New-Workflow "      $Line") | Should-BeCollection @()
        }

        It 'refuses <Line>' -ForEach @(
            @{ Line = '- uses: owner/name@v1'; Expected = '*not pinned to a commit*' }
            @{ Line = '- uses: owner/name@v1 # v1.2.3'; Expected = '*not pinned to a commit*' }
            @{ Line = "- uses: owner/name@$('a' * 39) # v1.2.3"; Expected = '*not pinned to a commit*' }
            @{ Line = '- "uses": owner/name'; Expected = '*not pinned to a commit*' }
            @{ Line = "- uses: owner/name@$('a' * 40)"; Expected = '*needs its version*' }
            @{ Line = "- uses: owner/name@$('a' * 40) # main"; Expected = '*needs its version*' }
            @{ Line = "- uses: owner/name@$('a' * 40) # the build"; Expected = '*needs its version*' }
            @{ Line = '- uses: docker://alpine:3'; Expected = '*not pinned to a digest*' }
        ) {
            $problems = @(Get-Problem (New-Workflow "      $Line"))
            $problems.Count | Should-Be 1
            $problems[0] | Should-BeLikeString "10: pin: $Expected"
        }

        It 'refuses <Line>, which it cannot read' -ForEach @(
            @{ Line = "- { uses: owner/name@$('a' * 40) } # v1.2.3" }
            @{ Line = '- {name: a, "uses": owner/name@v1}' }
            @{ Line = '- &step uses: owner/name@v1' }
            @{ Line = '- uses: &name owner/name@v1' }
            @{ Line = '- uses:' }
        ) {
            Get-Problem (New-Workflow "      $Line") | Should-BeLikeString '10: form: *'
        }

        It 'needs no version for a commit of the own repository' {
            $lines = New-Workflow "      - uses: owner/name/folder@$Sha"
            Get-Problem $lines -Repository 'Owner/Name' | Should-BeCollection @()
            Get-Problem $lines -Repository 'owner/nam' | Should-BeCollection -Count 1
            Get-Problem (New-Workflow '      - uses: owner/name/folder@main') -Repository 'owner/name' |
                Should-BeCollection -Count 1
        }

        It 'reads the steps of an action, which has no head' {
            Get-Problem @('runs:', '  using: composite', '  steps:', '    - uses: owner/name@v1') -Path '.github/actions/a/action.yml' |
                Should-BeLikeString '4: pin: *'
        }
    }

    Context 'for the own repository' {
        It 'needs no version for a commit of it, in any capital letters' {
            Get-Problem (New-Workflow "      - uses: Owner/NA.ME/x@$Sha") -Repository 'owner/na.me' |
                Should-BeCollection @()
        }

        It 'needs one for another repository whose name fits only when the dot is taken for any character' {
            Get-Problem (New-Workflow "      - uses: owner/naxme/x@$Sha") -Repository 'owner/na.me' |
                Should-BeLikeString '*needs its version*'
        }
    }

    It 'takes a root relative to the current location' {
        Set-RepositoryFile $TestDrive 'relative/.github/workflows/a.yml' 'name: A', 'on: push'
        Push-Location -LiteralPath (Join-Path $TestDrive 'relative')
        try
        {
            Get-WorkflowFormProblem -Root '.' -Paths $script:Workflow | Should-BeLikeString '*: concurrency: *'
        }
        finally
        {
            Pop-Location
        }
    }

    Context 'for a checkout' {
        It 'wants persist-credentials: false in the same step' {
            $checkout = "      - uses: actions/checkout@$Sha # v6"
            Get-Problem (New-Workflow $checkout, '        with:', '          persist-credentials: false') |
                Should-BeCollection @()
            Get-Problem (New-Workflow '      - name: Checkout', '        with:',
                '          persist-credentials: false', '', "        uses: actions/checkout@$Sha # v6") |
                Should-BeCollection @()
            Get-Problem (New-Workflow $checkout) | Should-BeLikeString '10: credentials: *'
            Get-Problem (New-Workflow $checkout, '        with:', '          persist-credentials: true') |
                Should-BeLikeString '10: credentials: *'
            Get-Problem (New-Workflow $checkout, '      - run: a', '        with:', '          persist-credentials: false') |
                Should-BeLikeString '10: credentials: *'
            Get-Problem (New-Workflow "      - uses: Actions/Checkout@$Sha # v6") | Should-BeLikeString '10: credentials: *'
        }

        It 'reads the inputs in braces' {
            $checkout = "      - uses: actions/checkout@$Sha # v6"
            Get-Problem (New-Workflow $checkout, '        with: { persist-credentials: false }') |
                Should-BeCollection @()
            Get-Problem (New-Workflow $checkout, '        with: { ref: main, persist-credentials: false }') |
                Should-BeCollection @()
            Get-Problem (New-Workflow $checkout, '        with: { persist-credentials: true }') | Should-BeLikeString '10: credentials: *'
            Get-Problem (New-Workflow $checkout, '        # with: { persist-credentials: false }') | Should-BeLikeString '10: credentials: *'
            Get-Problem (New-Workflow $checkout, '        with: { ref: main } # { persist-credentials: false }') |
                Should-BeLikeString '10: credentials: *'
        }
    }

    Context 'for the head' {
        It 'refuses inherited secrets' {
            Get-Problem @(
                'on: workflow_call', 'permissions: {}', 'jobs:', '  a:', '    uses: $/.github/workflows/b.yml',
                '    secrets: inherit'
            ) | Should-BeLikeString '6: secrets: *'
        }

        It 'takes the permissions from the workflow or from every job' {
            $jobs = @(
                'on: workflow_call', 'jobs:', '  one:', '    permissions:', '      contents: read', '    runs-on: x',
                '    timeout-minutes: 5', '  two:', '    runs-on: x', '    timeout-minutes: 5'
            )
            Get-Problem $jobs | Should-BeLikeString '8: permissions: * the job two *'
            Get-Problem (@('permissions: {}') + $jobs) | Should-BeCollection @()
        }

        It 'wants a time limit for each job with a runner' {
            $lines = @(
                'on: workflow_call', 'permissions: {}', 'jobs:', '    # the first job', '    one:',
                '        runs-on: x', '        steps:', '            - run: a', '              timeout-minutes: 5',
                '    two:', '        uses: $/.github/workflows/b.yml'
            )
            Get-Problem $lines | Should-BeLikeString '5: timeout: the job one *'
        }

        It 'refuses a job in braces and steps in brackets, which it cannot read' {
            $head = @('on: workflow_call', 'permissions: {}')
            $problems = @(Get-Problem ($head + @('jobs:', '  one: { runs-on: x, steps: [{ uses: owner/name@v1 }] }', '  two: { runs-on: x }')))
            $problems | Should-BeCollection -Count 2 -ErrorAction Stop
            $problems | Should-All { $_ | Should-BeLikeString '?: form: *' -CaseSensitive }
            Get-Problem ($head + 'jobs: { one: { runs-on: x } }') | Should-BeLikeString '3: form: *'
            Get-Problem ($head + @(
                    'jobs:', '  one:', '    runs-on: x', '    timeout-minutes: 5', '    steps: [{ run: a }]'
                )) | Should-BeLikeString '7: form: *'
        }

        It 'wants a concurrency group unless other workflows can call the workflow' {
            Get-Problem @('on: push', 'permissions: {}', 'jobs:') | Should-BeLikeString '1: concurrency: *'
            Get-Problem @('on: [workflow_dispatch, workflow_call]', 'permissions: {}', 'jobs:') | Should-BeCollection @()
            Get-Problem @('on: { push: }', 'permissions: {}', 'jobs:') | Should-BeLikeString '1: concurrency: *'
        }
    }

    Context 'with a waiver' {
        It 'takes one with a reason on the line or the line above' {
            $checkout = "      - uses: actions/checkout@$Sha # v6"
            Get-Problem (New-Workflow '      # workflow-form: allow-credentials - a later step pushes', $checkout) |
                Should-BeCollection @()
            Get-Problem (New-Workflow "$checkout # workflow-form: allow-credentials - a later step pushes") |
                Should-BeCollection @()
            Get-Problem (New-Workflow '      # workflow-form: allow-credentials', $checkout) |
                Should-BeCollection -Count 1
            Get-Problem (New-Workflow '      # workflow-form: allow-pin - a later step pushes', $checkout) |
                Should-BeCollection -Count 1
        }

        It 'takes one for the concurrency group anywhere in the file' {
            Get-Problem @(
                '# A comment', 'on: push', 'permissions: {}',
                '# workflow-form: allow-concurrency - each run handles one comment', 'jobs:'
            ) | Should-BeCollection @()
        }
    }
}
