#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'LocalCheckWorkflowReader'

    # Each entry as path = value with its line number
    function script:Get-Read
    {
        [CmdletBinding()]
        [OutputType([string])]
        param([string[]]$Line)

        $document = Read-WorkflowDocument -Lines $Line -Path '.github/workflows/a.yml'

        return $document.Entry | ForEach-Object { "$($_.Index + 1) $($_.Path) = $($_.Value)" }
    }
}

Describe 'Read-WorkflowDocument' {
    It 'names each key and item by its path, with a list in the column of its key' {
        Get-Read @(
            '# a comment', 'on:', '  push:', '    branches:', '    - main', '    - ''dev/**'' # quoted',
            '  "schedule":', '    - cron: "17 5 * * 1"', 'jobs:'
        ) | Should-BeCollection @(
            '2 on = ', '3 on/push = ', '4 on/push/branches = ', '5 on/push/branches/0 = main', '6 on/push/branches/1 = dev/**',
            '7 on/schedule = ', '8 on/schedule/0 = ', '8 on/schedule/0/cron = 17 5 * * 1', '9 jobs = '
        )
    }

    It 'reads the keys of a step behind its dash and the keys after it' {
        Get-Read @('steps:', '  - name: A', '    with:', '      a: b', '  -', '    run: c', 'name: D') | Should-BeCollection @(
            '1 steps = ', '2 steps/0 = ', '2 steps/0/name = A', '3 steps/0/with = ', '4 steps/0/with/a = b',
            '5 steps/1 = ', '6 steps/1/run = c', '7 name = D'
        )
    }

    It 'keeps the text of a block scalar with its lines and reads no key in it' {
        $document = Read-WorkflowDocument -Path 'a.yml' -Lines @(
            'a:', '  run: |- # note', '    uses: x', '', '      deeper', '  b: >+', '    c: d', 'e: f')
        $document.ByPath.Keys | Sort-Object | Should-BeCollection @('a', 'a/b', 'a/run', 'e')
        $document.ByPath['a/run'].Kind | Should-BeString 'Block'
        $document.ByPath['a/run'].Value | Should-BeString "uses: x`n`n  deeper"
        $document.ByPath['a/run'].Text.Index | Should-BeCollection @(2, 3, 4)
        $document.Comment[1] | Should-BeString 'note'
    }

    It 'reads <Case>' -ForEach @(
        @{ Case = 'a value over several lines'; Lines = @('a: b', '  c: d', '', '  e', 'f: g'); Value = 'b c: d e' }
        @{ Case = 'a value on the next line'; Lines = @('a:', '  b c', 'f: g'); Value = 'b c' }
        @{ Case = 'quotes over several lines'; Lines = @('a: "b \"c\"', '  uses: d"', 'f: g'); Value = 'b "c" uses: d' }
        @{ Case = 'two single quotes'; Lines = @('a: ''b''''c # d'' # e', 'f: g'); Value = 'b''c # d' }
        @{ Case = 'a comment behind a plain value'; Lines = @('a: echo ''b # c''', 'f: g'); Value = 'echo ''b' }
        @{ Case = 'a hash inside a plain value'; Lines = @('a: b#c ${{ d }}', 'f: g'); Value = 'b#c ${{ d }}' }
    ) {
        Get-Read $Lines | Should-BeCollection @("1 a = $Value", "$($Lines.Count) f = g")
    }

    It 'reads braces and brackets, also over several lines, into the same paths' {
        $read = Get-Read @(
            'on: [push, "pull_request"]', 'a: { b: c, ''d'':${{ e }}, f: [g], h: {}, i: j:k }', 'l: [', '  m, # n',
            '  { o: ''p}'' },', ']', 'r: s'
        )
        $read | Where-Object { $_ -cmatch ' (?:on|a|l)/' } | Should-BeCollection @(
            '1 on/0 = push', '1 on/1 = pull_request', '2 a/b = c', '2 a/d = ${{ e }}', '2 a/f = [', '2 a/f/0 = g',
            '2 a/h = {', '2 a/i = j:k', '4 l/0 = m', '5 l/1 = {', '5 l/1/o = p}'
        )
        $read[-1] | Should-BeString '7 r = s'
    }

    It 'marks an anchor and reads the keys below it' {
        $document = Read-WorkflowDocument -Path 'a.yml' -Lines @('paths: &paths', '  - a', 'other: *paths', '- &b uses: c')
        $document.ByPath['paths'].Anchor | Should-BeTrue
        $document.ByPath['paths/0'].Value | Should-BeString 'a'
        $document.ByPath['other'].Value | Should-BeString '*paths'
        $document.Unread | Should-BeCollection @()
    }

    It 'names the lines that it cannot read' {
        $document = Read-WorkflowDocument -Path 'a.yml' -Lines @('a: b', 'c d', 'e: { f')
        $document.Unread | Should-BeCollection @(1, 2)
    }
}

Describe 'Get-WorkflowEvent' {
    It 'reads <On>' -ForEach @(
        @{ On = @('on: push') }
        @{ On = @('on: [push]') }
        @{ On = @('on: { push: }') }
        @{ On = @('on:', '  push:') }
        @{ On = @('on:', '- push') }
    ) {
        (Get-WorkflowEvent -Document (Read-WorkflowDocument -Path 'a.yml' -Lines $On)).Name |
            Should-BeString 'push'
    }
}
