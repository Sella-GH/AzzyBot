#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    . (Join-Path $PSScriptRoot '../TestHelpers.ps1')
    Import-ScriptModule 'DocsCheckSentence'
}

Describe 'Split-DocsCheckSentence' {
    It 'splits <Line>' -ForEach @(
        @{ Line = 'One. Two. Three.'; Part = 'One.', 'Two.', 'Three.' }
        @{ Line = 'Is it so? Yes! Done.'; Part = 'Is it so?', 'Yes!', 'Done.' }
        @{ Line = 'See README.md. Then v1.2. Then done.'; Part = 'See README.md.', 'Then v1.2.', 'Then done.' }
        @{ Line = 'It ended in 2026. Then it began.'; Part = 'It ended in 2026.', 'Then it began.' }
        @{ Line = 'It returns the album art. The rest follows.'; Part = 'It returns the album art.', 'The rest follows.' }
        @{ Line = 'He said "stop." Then he left.'; Part = 'He said "stop."', 'Then he left.' }
        @{ Line = 'It is done (really.) Then not.'; Part = 'It is done (really.)', 'Then not.' }
        @{ Line = 'Run `a. B`. Then [C. D](x.md). Then go.'; Part = 'Run `a. B`.', 'Then [C. D](x.md).', 'Then go.' }
        @{ Line = 'Read https://example.test/a. Then act.'; Part = 'Read https://example.test/a.', 'Then act.' }
        @{ Line = 'The rest. **Rule.** Text.'; Part = 'The rest.', '**Rule.**', 'Text.' }
        @{ Line = '**Rule.** First. Second.'; Part = '**Rule.** First.', 'Second.' }
        @{ Line = '**Rule.** Text here. More text.'; Part = '**Rule.** Text here.', 'More text.' }
        @{ Line = 'Text. **Rule.** Text here.'; Part = 'Text.', '**Rule.**', 'Text here.' }
        @{ Line = 'It runs by itself. `store.py --rebuild` does it.'; Part = 'It runs by itself.', '`store.py --rebuild` does it.' }
        @{ Line = 'Done. [the guide](a.md) says why.'; Part = 'Done.', '[the guide](a.md) says why.' }
        @{ Line = 'Done. [`gh`](a.md) says why.'; Part = 'Done.', '[`gh`](a.md) says why.' }
        @{ Line = 'Read on. **never** push.'; Part = 'Read on.', '**never** push.' }
        @{ Line = 'It takes long. 5 minutes are normal.'; Part = 'It takes long.', '5 minutes are normal.' }
        @{ Line = 'It targets net10.0. .NET 11 is next.'; Part = 'It targets net10.0.', '.NET 11 is next.' }
        @{ Line = 'Read it. .editorconfig holds the rest.'; Part = 'Read it.', '.editorconfig holds the rest.' }
        @{ Line = 'The call waits 500 ms. It then fails.'; Part = 'The call waits 500 ms.', 'It then fails.' }
        @{ Line = '**Never** rewrite it, **ever.** Add a new one.'; Part = '**Never** rewrite it, **ever.**', 'Add a new one.' }
        @{ Line = '- Call `a`. `b` follows.'; Part = 'Call `a`.', '`b` follows.' }
    ) {
        (Split-DocsCheckSentence $Line).Parts | Should-BeCollection $Part
    }

    It 'keeps <Line> whole' -ForEach @(
        @{ Line = '**The `**/bin` folders are output.** They are ignored.' }
        @{ Line = '*The `*.g.cs` files are generated.* Never edit them.' }
        @{ Line = '_Use snake_case names._ The hook reads them.' }
        @{ Line = '*Read the **whole** page.* Then do it.' }
        @{ Line = '_Keep __init__ as it is._ Then do it.' }
        @{ Line = 'Use a tool, e.g. Node, for it.' }
        @{ Line = 'Use a tool, e.g. The one we know.' }
        @{ Line = 'That is, i.e. Another way.' }
        @{ Line = 'Read the docs, vs. Other docs.' }
        @{ Line = 'Dr. Smith and J. Doe met approx. Monday, Tue., etc. Then left.' }
        @{ Line = 'Ask Ms. Smith about it.' }
        @{ Line = 'Use a runtime, e.g. .NET 11.' }
        @{ Line = 'Answer No. Four.' }
        @{ Line = 'Fix it at approx. Noon.' }
        @{ Line = 'It is v1.2 Is the version.' }
        @{ Line = 'It is README.md Is the file.' }
        @{ Line = 'It is example.com Is the domain.' }
        @{ Line = 'It costs 1.5 Euro.' }
        @{ Line = 'Wait... Then what?' }
        @{ Line = "Wait$([char]0x2026) Then what?" }
        @{ Line = 'Run `git status. Then` now.' }
        @{ Line = 'See [the guide](docs/a.md. Then) here.' }
        @{ Line = 'See <https://example.test/a. Then> here.' }
        @{ Line = 'Use <a href="x. Y">this</a> link.' }
        @{ Line = 'Done (see X. Y) now.' }
        @{ Line = 'Done [see X. Y] now.' }
        @{ Line = 'He said "stop. Then go" and left.' }
        @{ Line = "He said $([char]0x201C)stop. Then go$([char]0x201D) and left." }
        @{ Line = 'Step 1. Do it.' }
        @{ Line = 'Plan B. Then wait.' }
        @{ Line = '1. Text here' }
        @{ Line = '12. Text here' }
        @{ Line = '- Text here' }
        @{ Line = '* Text here' }
        @{ Line = '+ Text here' }
        @{ Line = 'a) Text here' }
        @{ Line = '1) Text here' }
        @{ Line = 'b. Text here' }
        @{ Line = '- [ ] Text here' }
        @{ Line = '**Rule.** Text here.' }
        @{ Line = '- **Rule.** Text here.' }
        @{ Line = '*Rule.* Text here.' }
        @{ Line = '__Rule.__ Text here.' }
        @{ Line = '- **Rule?** Text here.' }
        @{ Line = '**Rule**. Text here.' }
        @{ Line = 'Name a file, e.g. `x.ps1`, or two.' }
        @{ Line = 'Name a file, e.g. `x.ps1` or two.' }
        @{ Line = 'Take some, i.e. 5 of them.' }
        @{ Line = 'See no. 5 and approx. 10 more.' }
        @{ Line = 'Send max. 15 requests in min. 5 minutes.' }
        @{ Line = 'It ran on 5 Dec. 2026 and again.' }
        @{ Line = 'See ref. [1] and use the opt. `--x` flag.' }
        @{ Line = 'Do step 1. `x` runs then.' }
        @{ Line = 'Read it. <!-- `why` -->' }
        @{ Line = 'Wait... `x` comes later.' }
        @{ Line = 'Run `a. 5` or `b. [c]` now.' }
        @{ Line = 'See [a. `b`](x.md) now.' }
        @{ Line = 'Keep (see a. `b`) in mind.' }
        @{ Line = 'The order stays. 2) comes next' }
        @{ Line = 'The order stays. 2. comes next' }
        @{ Line = '1. `x` runs first.' }
        @{ Line = '- **Rule.** `x` runs first.' }
        @{ Line = 'It is version 1.5 of it.' }
        @{ Line = 'It holds. [^1] shows the measurement.' }
    ) {
        (Split-DocsCheckSentence $Line).Parts.Count | Should-Be 1
    }
}

Describe 'ConvertTo-DocsCheckSentenceLine' {
    It 'keeps the indentation and prefix of <Line>' -ForEach @(
        @{ Line = '- One. Two.'; Result = '- One.', '  Two.' }
        @{ Line = '1. One. Two.'; Result = '1. One.', '   Two.' }
        @{ Line = '   - One. Two.'; Result = '   - One.', '     Two.' }
        @{ Line = '  One. Two.'; Result = '  One.', '  Two.' }
        @{ Line = '> One. Two.'; Result = '> One.', '> Two.' }
        @{ Line = '> - One. Two.'; Result = '> - One.', '>   Two.' }
        @{ Line = 'Fine.'; Result = , 'Fine.' }
    ) {
        ConvertTo-DocsCheckSentenceLine $Line | Should-BeCollection $Result
    }
}

Describe 'Test-DocsCheckSentenceCandidate' {
    It 'tells a line that can hold two sentences' {
        Test-DocsCheckSentenceCandidate 'One. Two.' | Should-BeTrue
        Test-DocsCheckSentenceCandidate 'One, two. and three' | Should-BeFalse
    }
}
