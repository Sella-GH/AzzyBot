#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    . (Join-Path $PSScriptRoot '../WorkflowTestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowForm'

    $script:Action = '.github/actions/a/action.yml'
}

Describe 'The rules of conditions, expressions and scripts' {
    Context 'always' {
        It 'refuses always() in <Case>' -ForEach @(
            @{ Case = 'a step'; Lines = @('      - if: always()', '        run: a'); Line = 11 }
            @{ Case = 'braces'; Lines = @('      - if: ${{ Always () && env.a }}', '        run: a'); Line = 11 }
            @{ Case = 'a block'; Lines = @('      - if: >-', '          github.ref &&', '          always()', '        run: a'); Line = 12 }
        ) {
            Get-FormProblem (New-FormWorkflow -Step $Lines) | Should-BeLikeString "${Line}: always: *"
        }

        It 'refuses it in a job without needs and in an action' {
            Get-FormProblem (New-FormWorkflow -Job '    if: always()') | Should-BeLikeString '10: always: *'
            Get-FormProblem (New-FormAction '    - if: always()', '      run: a') -Path $Action | Should-BeLikeString '5: always: *'
        }

        It 'passes <Case>' -ForEach @(
            @{ Case = 'a job with needs'; Job = @('    needs: a', '    if: always()'); Step = '      - run: a' }
            @{ Case = 'not cancelled'; Job = @(); Step = '      - if: ${{ !cancelled() }}', '        run: a' }
            @{ Case = 'a text'; Job = @(); Step = '      - if: contains(github.ref, ''always()'')', '        run: a' }
        ) {
            Get-FormProblem (New-FormWorkflow -Job $Job -Step $Step) | Should-BeCollection @()
        }

        It 'takes a waiver' {
            $step = '      # workflow-form: allow-always - the log is wanted after a cancel too', '      - if: always()', '        run: a'
            Get-FormProblem (New-FormWorkflow -Step $step) | Should-BeCollection @()
        }
    }

    Context 'actor' {
        It 'refuses github.actor in <Case>' -ForEach @(
            @{ Case = 'a step'; Lines = New-Object string[] 0; Step = @('      - if: github.actor == ''x''', '        run: a'); Line = 11 }
            @{ Case = 'a job'; Lines = @('    if: ${{ github.actor != ''x'' }}'); Step = @('      - run: a'); Line = 10 }
        ) {
            Get-FormProblem (New-FormWorkflow -Job $Lines -Step $Step) | Should-BeLikeString "${Line}: actor: *"
        }

        It 'refuses it in an action' {
            Get-FormProblem (New-FormAction '    - if: github.actor == ''x''', '      run: a') -Path $Action |
                Should-BeLikeString '5: actor: *'
        }

        It 'passes <Line>' -ForEach @(
            @{ Line = '      - if: github.actor_id == ''1''' }
            @{ Line = '      - if: github.event.pull_request.user.login == ''x''' }
            @{ Line = '      - if: contains(env.a, ''github.actor'')' }
            @{ Line = '      - env: { A: "${{ github.actor }}" }' }
        ) {
            Get-FormProblem (New-FormWorkflow -Step $Line, '        run: a') | Should-BeCollection @()
        }

        It 'takes a waiver' {
            $step = '      - if: github.actor == ''x'' # workflow-form: allow-actor - the start by hand counts here', '        run: a'
            Get-FormProblem (New-FormWorkflow -Step $step) | Should-BeCollection @()
        }
    }

    Context 'choice' {
        It 'refuses <Value>' -ForEach @(
            @{ Value = '${{ inputs.a && ''x'' || ''y'' }}' }
            @{ Value = '-arm${{ matrix.arch == ''arm64'' && ''-arm'' || '''' }}' }
            @{ Value = '${{ inputs.a && inputs.token || '''' }}' }
            @{ Value = '${{ inputs.a && true || false }}' }
            @{ Value = '${{ format(''{0}'', inputs.a && ''x'' || ''y'') }}' }
            @{ Value = '${{ inputs.a && ''}}'' || ''y'' }}' }
            @{ Value = '${{ a == 1 && b || c == 2 }}' }
            @{ Value = '${{ a && b == 1 || c }}' }
            @{ Value = '${{ a || b && ''x'' || ''y'' }}' }
        ) {
            Get-FormProblem (New-FormWorkflow -Job "    env: { A: `"$($Value.Replace('"', '\"'))`" }") |
                Should-BeLikeString '10: choice: *'
        }

        It 'passes <Value>' -ForEach @(
            @{ Value = '${{ a || b }}' }
            @{ Value = '${{ a || b && c }}' }
            @{ Value = '${{ a && b }}' }
            @{ Value = '${{ a == 1 && b == 2 || c != 3 }}' }
            @{ Value = '${{ a && !b || contains(c, ''d'') }}' }
            @{ Value = '${{ a && startsWith(b, ''c'') || endsWith(b, ''d'') }}' }
            @{ Value = '${{ a && success() || (b == 1 || c == 2) }}' }
            @{ Value = '${{ a && (b >= 1) || always() }}' }
            @{ Value = '${{ (a && b) || c }}' }
            @{ Value = '${{ contains(a, ''&&'') || ''x || y'' }}' }
            @{ Value = '${{ case(a == 1 && b, ''x'', ''y'') }}' }
            @{ Value = 'a && b || c' }
        ) {
            Get-FormProblem (New-FormWorkflow -Job "    env: { A: `"$Value`" }") | Should-BeCollection @()
        }

        It 'passes the key if of a step and of a job' {
            $job = '    if: ${{ a && ''x'' || ''y'' }}'
            $step = '      - if: ${{ a && ''x'' || ''y'' }}', '        run: a'
            Get-FormProblem (New-FormWorkflow -Job $job -Step $step) | Should-BeCollection @()
        }

        It 'reads a block scalar and an action' {
            $step = '      - uses: owner/name@0000000000000000000000000000000000000000 # v1.0.0', '        with:',
            '          args: |', '            one', '            ${{ a && ''x'' || ''y'' }}'
            Get-FormProblem (New-FormWorkflow -Step $step) | Should-BeLikeString '15: choice: *'
            Get-FormProblem (New-FormAction '    - env:', '        A: ${{ a && ''x'' || ''y'' }}') -Path $Action |
                Should-BeLikeString '6: choice: *'
        }

        It 'takes a waiver at the key of a block scalar too' {
            $step = '      - uses: owner/name@0000000000000000000000000000000000000000 # v1.0.0', '        with:',
            '          # workflow-form: allow-choice - both values are full', '          args: |', '            one', '',
            '            ${{ a && ''x'' || ''y'' }}'
            Get-FormProblem (New-FormWorkflow -Step $step) | Should-BeCollection @()
        }
    }

    Context 'expression' {
        It 'refuses one finding for each line of a script' {
            $step = '      - run: |', '          printf ${{ a }} ${{ b }}', '          printf b', '          # ${{ c }}'
            $problems = @(Get-FormProblem (New-FormWorkflow -Step $step))
            $problems | Should-BeCollection -Count 2 -ErrorAction Stop
            $problems[0] | Should-BeLikeString '12: expression: *'
            $problems[1] | Should-BeLikeString '14: expression: *'
        }

        It 'refuses it in <Case>' -ForEach @(
            @{ Case = 'a script on the line of the key'; Lines = @('      - run: printf ${{ a }}'); Line = 11 }
            @{ Case = 'a script over several lines without |'; Lines = @('      - run: printf', '          ${{ a }}'); Line = 12 }
            @{ Case = 'the script of github-script'; Lines = @('      - uses: actions/github-script@0000000000000000000000000000000000000000 # v7.0.0', '        with:', '          script: core.info("${{ a }}")'); Line = 13 }
        ) {
            Get-FormProblem (New-FormWorkflow -Step $Lines) | Should-BeLikeString "${Line}: expression: *"
        }

        It 'refuses it in an action' {
            Get-FormProblem (New-FormAction '    - run: printf ${{ inputs.a }}') -Path $Action | Should-BeLikeString '5: expression: *'
        }

        It 'passes <Case>' -ForEach @(
            @{ Case = 'the value in env'; Lines = @('      - env:', '          A: ${{ a }}', '        run: printf "$A"') }
            @{ Case = 'the input script of another action'; Lines = @('      - uses: owner/name@0000000000000000000000000000000000000000 # v1.0.0', '        with:', '          script: ${{ a }}') }
            @{ Case = 'a comment of the file'; Lines = @('      - run: a # ${{ a }}') }
        ) {
            Get-FormProblem (New-FormWorkflow -Step $Lines) | Should-BeCollection @()
        }

        It 'takes a waiver in the script, on the line above, and above the key run' {
            $inside = '      - run: |', '          # workflow-form: allow-expression - a number of the run', '          printf ${{ github.run_number }}'
            Get-FormProblem (New-FormWorkflow -Step $inside) | Should-BeCollection @()
            $above = '      # workflow-form: allow-expression - a number of the run', '      - run: |', '          a', '          printf ${{ github.run_number }}'
            Get-FormProblem (New-FormWorkflow -Step $above) | Should-BeCollection @()
        }
    }

    Context 'delimiter' {
        It 'refuses <Script>' -ForEach @(
            @{ Script = 'printf "notes<<EOF" >> "$GITHUB_OUTPUT"' }
            @{ Script = 'printf ''patterns<<END'' >> $GITHUB_ENV' }
            @{ Script = 'printf "${name}<<$delimiter" >> "$GITHUB_OUTPUT"' }
            @{ Script = 'printf ''%s<<EOF\n'' "$name" >> "$GITHUB_OUTPUT"' }
            @{ Script = 'printf "a=1\nnotes<<EOF" >> "$GITHUB_OUTPUT"' }
            @{ Script = '"notes<<EOF" >> $env:GITHUB_OUTPUT' }
        ) {
            Get-FormProblem (New-FormWorkflow -Step '      - run: |', "          $Script") | Should-BeLikeString '12: delimiter: *'
        }

        It 'finds the redirection on another line and reads an action' {
            $step = '      - run: |', '          {', '            printf ''notes<<END''', '            git log', '            printf END', '          } >> "$GITHUB_OUTPUT"'
            Get-FormProblem (New-FormWorkflow -Step $step) | Should-BeLikeString '13: delimiter: *'
            Get-FormProblem (New-FormAction '    - run: printf "a<<EOF" >> "$GITHUB_ENV"') -Path $Action |
                Should-BeLikeString '5: delimiter: *'
        }

        It 'passes <Script>' -ForEach @(
            @{ Script = 'cat <<EOF >> "$GITHUB_OUTPUT"' }
            @{ Script = 'cat <<-''EOF'' >> "$GITHUB_ENV"' }
            @{ Script = 'cat<<"EOF" >> "$GITHUB_OUTPUT"' }
            @{ Script = 'grep a <<< "$b" >> "$GITHUB_OUTPUT"' }
            @{ Script = 'printf "mask=$((1<<bits))" >> "$GITHUB_OUTPUT"' }
            @{ Script = '# printf "notes<<EOF" >> "$GITHUB_OUTPUT"' }
            @{ Script = 'printf "notes<<EOF" > notes.txt' }
        ) {
            Get-FormProblem (New-FormWorkflow -Step '      - run: |', "          $Script") | Should-BeCollection @()
        }

        It 'takes a waiver' {
            $step = '      - run: |', '          # workflow-form: allow-delimiter - the text is our own', '          printf "a<<EOF" >> "$GITHUB_OUTPUT"'
            Get-FormProblem (New-FormWorkflow -Step $step) | Should-BeCollection @()
        }
    }
}
