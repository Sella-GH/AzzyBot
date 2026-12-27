#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../LocalCheckTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckActionlint', 'LocalCheckTools', 'LocalCheckRun', 'LocalCheckDefinition'

    function script:New-RepositoryContext
    {
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param([hashtable]$File = @{})

        return New-TestContext (New-TestDefinition) (New-Repository 'actionlint' $File)
    }

    # A workflow with one job around the lines of its steps
    function script:New-Workflow
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$Step, [string[]]$Head = @())

        return @('on: push') + $Head + @('jobs:', '  a:', '    runs-on: ubuntu-latest', '    steps:') + $Step
    }

    $script:Action = @(
        'name: Greet', 'description: Greets', 'inputs:', '  who:', '    description: The name', '    required: true',
        'runs:', '  using: composite', '  steps:', '    - run: printf hello', '      shell: bash'
    )
}

Describe 'Invoke-ActionlintStep' {
    It 'passes without a workflow and needs no tool' {
        Mock -ModuleName LocalCheckActionlint Install-PinnedTool { throw 'not needed' }
        (Invoke-ActionlintStep (New-RepositoryContext) (New-LogFile)).Detail | Should-BeString 'no workflow'
    }

    It 'gives the pinned ShellCheck to actionlint and turns pyflakes off' {
        Mock -ModuleName LocalCheckActionlint Install-PinnedTool { "the $Name" }
        Mock -ModuleName LocalCheckActionlint Invoke-Logged { 0 }
        $own = New-RepositoryContext @{ '.github/workflows/ci.yml' = 'on: push' }
        (Invoke-ActionlintStep $own (New-LogFile)).Status | Should-BeString 'PASS'
        Should-Invoke Invoke-Logged -ModuleName LocalCheckActionlint -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'the actionlint' -and $Arguments[0] -eq '-shellcheck=the shellcheck' -and
            $Arguments[1] -eq '-pyflakes=' -and $Arguments[-1] -eq '.github/workflows/ci.yml' -and
            $Environment.SHELLCHECK_OPTS -ceq '--enable=all'
        }
    }

    It 'gives a workflow with a script that does not fit into the pipe to actionlint without ShellCheck' {
        Mock -ModuleName LocalCheckActionlint Install-PinnedTool { "the $Name" }
        Mock -ModuleName LocalCheckActionlint Invoke-Logged { 0 }
        $long = New-Workflow (@('      - run: |') + @("          echo '$('x' * 90)'") * 700 + @('      - run: true'))
        # Ten spaces before each line make this one longer than the pipe, but actionlint takes them away
        $short = New-Workflow (@('      - name: b', '        run: |') + @("          echo '$('x' * 20)'") * 140)
        $own = New-RepositoryContext @{ '.github/workflows/long.yml' = $long; '.github/workflows/short.yml' = $short }
        $result = Invoke-ActionlintStep $own (New-LogFile)
        $result.Status | Should-BeString 'PASS'
        $result.Detail | Should-BeLikeString 'without ShellCheck*: long.yml'
        foreach ($pair in @('', 'long.yml'), @('the shellcheck', 'short.yml'))
        {
            Should-Invoke Invoke-Logged -ModuleName LocalCheckActionlint -Times 1 -Exactly -ParameterFilter {
                $Arguments[0] -eq "-shellcheck=$($pair[0])" -and
                (@($Arguments -like '.github/*') -join ' ') -eq ".github/workflows/$($pair[1])"
            }
        }

        Mock -ModuleName LocalCheckActionlint Invoke-Logged { $Arguments[0] -eq '-shellcheck=' ? 1 : 0 }
        $result = Invoke-ActionlintStep $own (New-LogFile)
        $result.Status | Should-BeString 'FAIL'
        $result.Detail | Should-BeLikeString 'findings in the log, without ShellCheck*: long.yml'
    }

    It 'leaves the location and no copy behind, also when actionlint does not start' {
        Mock -ModuleName LocalCheckActionlint Install-PinnedTool { "the $Name" }
        Mock -ModuleName LocalCheckActionlint Initialize-LocalCheckWorkDirectory { $TestDrive }
        Mock -ModuleName LocalCheckActionlint Invoke-Logged { throw 'does not start' }
        $own = New-RepositoryContext @{ '.github/workflows/ci.yml' = 'on: push' }
        $before = (Get-Location).Path
        { Invoke-ActionlintStep $own (New-LogFile) } | Should-Throw -ExceptionMessage 'does not start'
        (Get-Location).Path | Should-BeString $before
        Get-ChildItem -LiteralPath $TestDrive -Filter 'local-check-workflows-*' | Should-BeCollection @()
    }

    It 'ends with a script that does not fit into the pipe' -Tag 'Network' {
        $long = New-Workflow (@('      - run: |') + @("          echo '$('x' * 90)'") * 700)
        $own = New-RepositoryContext @{ '.github/workflows/long.yml' = $long }
        (Invoke-ActionlintStep $own (New-LogFile)).Status | Should-BeString 'PASS'
    }

    It 'fails on the ShellCheck finding <Code> in a run step' -Tag 'Network' -ForEach @(
        @{ Code = 'SC2086'; Script = 'cat ${HOME}/file' }
        @{ Code = 'SC2250'; Script = 'cat "$HOME/file"' }
    ) {
        $own = New-RepositoryContext @{ '.github/workflows/planted.yml' = New-Workflow "      - run: $Script" }
        $log = New-LogFile
        (Invoke-ActionlintStep $own $log).Status | Should-BeString 'FAIL'
        Get-Content -Raw $log | Should-MatchString "planted\.yml.*$Code"
    }

    It 'accepts the keys and forms that actionlint does not know' -Tag 'Network' {
        $lines = New-Workflow -Head 'cache-mode: none', 'concurrency:', '  group: a', '  queue: max' -Step @(
            '      - id: one'
            '        background: true # the server'
            '        run: sleep 5'
            '      - background: true'
            '        uses: $/.github/actions/greet'
            '        with:'
            '          who: everybody'
            '      - wait: one'
            '      - name: End it'
            '        cancel: one'
            '      - wait-all:'
            '      - parallel:'
            '          - name: Say it'
            '            run: |'
            '              printf hello'
            '          - uses: $/.github/actions/greet'
            '            with:'
            '              who: nobody'
            '      - run: printf bye'
        )
        $own = New-RepositoryContext @{
            '.github/workflows/new.yml' = $lines
            '.github/actions/greet/action.yml' = $script:Action
        }
        $log = New-LogFile
        $result = Invoke-ActionlintStep $own $log
        $result.Status | Should-BeString 'PASS' -Because (Get-Content -Raw $log)
    }

    It 'still reads the inputs of an own action at $/, with the path and the line of the original' -Tag 'Network' {
        $own = New-RepositoryContext @{
            '.github/workflows/new.yml' = New-Workflow '      - uses: $/.github/actions/greet', '        with:', '          wait: 5'
            '.github/actions/greet/action.yml' = $script:Action
        }
        $log = New-LogFile
        (Invoke-ActionlintStep $own $log).Status | Should-BeString 'FAIL'
        $text = Get-Content -Raw $log
        $text | Should-MatchString '\.github[\\/]workflows[\\/]new\.yml:6:15: missing input "who"'
        $text | Should-MatchString 'new\.yml:8:11: input "wait" is not defined'
    }

    # When the pinned version knows a form, this test fails, and the help for the form goes from LocalCheckActionlint.psm1
    It 'still needs the help for <Form>' -Tag 'Network' -ForEach @(
        @{ Form = 'queue'; Head = @('concurrency:', '  group: a', '  queue: max'); Step = '      - run: "true"' }
        @{ Form = 'cache-mode'; Head = @('cache-mode: none'); Step = '      - run: "true"' }
        @{ Form = '$/'; Head = @(); Step = '      - uses: $/.github/actions/greet' }
        @{ Form = 'background'; Head = @(); Step = @('      - run: "true"', '        background: true') }
        @{ Form = 'wait'; Head = @(); Step = '      - wait: one' }
        @{ Form = 'wait-all'; Head = @(); Step = '      - wait-all: true' }
        @{ Form = 'cancel'; Head = @(); Step = '      - cancel: one' }
        @{ Form = 'parallel'; Head = @(); Step = @('      - parallel:', '          - run: "true"') }
    ) {
        $own = New-RepositoryContext @{ '.github/workflows/new.yml' = New-Workflow $Step $Head }
        $PSNativeCommandUseErrorActionPreference = $false
        $actionlint = Install-PinnedTool -Name actionlint
        Push-Location -LiteralPath $own.Root
        try
        {
            $output = & $actionlint -no-color -shellcheck= -pyflakes= 2>&1
        }
        finally
        {
            Pop-Location
        }
        $LASTEXITCODE | Should-Be 1 -Because "$output"
    }
}

Describe 'ConvertTo-ActionlintWorkflow' {
    BeforeAll {
        # The lines of the steps, as actionlint gets them
        function script:Convert-Step
        {
            [CmdletBinding()]
            [OutputType([string[]])]
            param([string[]]$Step)

            $lines = InModuleScope LocalCheckActionlint -Parameters @{ Line = New-Workflow $Step } {
                param($Line)
                ConvertTo-ActionlintWorkflow -Lines $Line
            }

            return $lines | Select-Object -Skip 5
        }
    }

    It 'empties the lines of the ids that a step waits for, <Case>' -ForEach @(
        @{ Case = 'deeper than the key'; Id = @('          - one', '', '          # the server', '          - two') }
        @{ Case = 'in the column of the key'; Id = @('        - one', '        - two') }
        @{ Case = 'in brackets'; Id = @('          [', '            one,', '          ]') }
    ) {
        Convert-Step (@('      - name: Wait', '        wait:') + $Id + @('        id: w', '      - run: a')) |
            Should-BeCollection (@('      - name: Wait', "        run: 'true'") + @('') * $Id.Count + @('        id: w', '      - run: a'))
    }

    It 'takes a dash in the block text of <Key> for no step' -ForEach @(@{ Key = 'run' }, @{ Key = 'args' }) {
        $lead = $Key -eq 'args' ? '          ' : '        '
        $before = @($Key -eq 'args' ? @('      - uses: docker://a', '        with:') : @('      - name: a'))
        $text = @("$lead${Key}: |", "$lead  - x", '', "$lead    wait: y", "$lead  - uses: `$/z", "$lead    background: true")
        Convert-Step ($before + $text + @('        background: true', '      - run: b')) |
            Should-BeCollection ($before + $text + @('', '      - run: b'))
    }

    It 'leaves the keys of the same name outside the steps' {
        $other = @(
            '        with:', '          wait: 5', '          cancel: true', '  b:', '    strategy:', '      matrix:', '        include:',
            '          - os: x', '            wait: 5'
        )
        Convert-Step (@('      - uses: a/b@c') + $other) | Should-BeCollection (@('      - uses: a/b@c') + $other)
    }

    It 'reads steps in the column of their key and those of a second job' {
        $lines = 'jobs:', '  a:', '    steps:', '    - wait: x', '    - run: a', '  b:', '    steps:', '      - cancel: x'
        InModuleScope LocalCheckActionlint -Parameters @{ Line = $lines } {
            param($Line)
            ConvertTo-ActionlintWorkflow -Lines $Line
        } | Should-BeCollection @(
            'jobs:', '  a:', '    steps:', "    - run: 'true'", '    - run: a', '  b:', '    steps:', "      - run: 'true'"
        )
    }

    It 'makes the steps of a group with parallel steps of the job, each on its line' {
        Convert-Step @(
            '      - parallel:', '          - name: a', '            run: |', '              - x', '', '                y',
            '          # the second', '          - uses: $/b', '            background: true', '      - wait-all: true'
        ) | Should-BeCollection @(
            "      - run: 'true'", '      - name: a', '        run: |', '          - x', '', '            y',
            '          # the second', '      - uses: ./b', '', "      - run: 'true'"
        )
    }
}
