---
title: PowerShell tests
type: rules
summary: What the Pester tests of the scripts cover, how a test file is built, and the rules for its names, examples, assertions, mocks and skipped tests.
audience: [agent, human]
covers: [scripts/Invoke-ScriptTest.ps1, scripts/LocalCheckPester.psm1, tests/scripts/TestHelpers.ps1]
last_reviewed: 2027-01-01
status: current
---

# PowerShell tests

These rules apply to the [Pester](https://pester.dev/) tests of the scripts.
How a script itself is written is in the [PowerShell rules](170-powershell.md).

## What is tested

1. **A script with a decision in it has Pester tests,** because the analyser checks the style and not the behaviour.
   No number is set for the coverage, because tests that check nothing reach it too.
2. **A test never depends on the network, the display language, the state of the clone, or another test or test file,** because it then fails on another machine or when it runs alone.
   What a test changes, it prepares in `BeforeEach`.
   [The local check](../500-operations/080-script-tests-on-linux.md) runs the tests on Linux too, each file in a process of its own.
3. **A test that needs a folder uses `$TestDrive`,** which Pester removes.
4. **A stand-in for a native program is a real file,** because a mock of Pester does not reach into a child process.
   It reads its options and refuses what the real program refuses, because a missing option otherwise passes the test.
5. **A test file runs beside every other one,** because the local check runs several at once.
   It writes only to `$TestDrive` or to a folder of a new name, and never to the repository, a shared folder or a setting of the user.
6. **A long test file is split by subject into files of the same folder,** each named `<name>.<Subject>.Tests.ps1`, because a run takes at least as long as its longest file.

## The form of a test file

1. **A test file loads `TestHelpers.ps1` in `BeforeAll`,** because that file sets strict mode and `Stop`, and a misspelled variable is otherwise empty and its check can pass.
   Strict mode at the top of the file does not reach the tests, because Pester runs them later in another scope.
2. **All code stands in `BeforeAll`, `BeforeEach`, `It`, `AfterEach` or `AfterAll`,** because Pester runs what stands directly in the file or in `Describe` while it searches for the tests, and its variables are gone when they run.
   What the search needs, such as a list of examples or the condition of a skip, stands in `BeforeDiscovery`.
3. **The name of a test says what the function does,** as a sentence without its subject, such as "refuses a name with a space", because it is all that a reader of a failure sees at first.
   It stands in single quotes, because PowerShell fills in a name with double quotes before the example exists.
4. **Tests that differ only in their data are one test with `-ForEach`,** because each example is then reported under its own name.
   The keyword `foreach` generates no tests, and `Describe` and `Context` are written out.
5. **A test whose list of examples may be empty says so with `-AllowNullOrEmptyForEach`.**
   The check for an empty list stays on for the run, because a function that no longer finds its examples would otherwise pass.
6. **The set-up of a test runs Git with `Invoke-RepositoryGit` of `TestHelpers.ps1`,** because a plain call that fails is noticed only later, as the wrong result of a check.
   The function throws with the output of Git and with what exists in the repository at that moment and a second later, which tells a file that is gone from one that could not be read for a moment.
   Nothing repeats the call, because the cause of the failure would then stay hidden.
7. **A test that needs a repository with a commit takes it from `New-Repository` or `New-RepositoryWithOrigin` of `TestHelpers.ps1`,** because they run Git only for the first repository with the same files in a test file and copy it for the others.
   A helper that adds commits or a branch to it gives its steps to `New-RepositoryCopy`, with a key that names everything they depend on.
   A start of Git costs more than all files of such a copy, above all on Windows, where the virus scanner looks at each start.
   A test that needs no repository makes none.

## Assertions

1. **A test compares with the assertions of Pester that have a hyphen, such as `Should-Be`, and never with the old ones, such as `Should -Be`,** because an old one lets wrong values pass.
   `'no' | Should -BeTrue` passes, for example, and so does the text of an error.
   The [local check](../500-operations/090-choice-of-the-script-tests.md#how-the-tests-run) fails a test with an old one.
2. **A test checks one behaviour, with as many checks as that needs,** because its name then says what is broken.
   A run reports every check that fails and not only the first one.
   A check on which the next lines of the test depend has `-ErrorAction Stop`.
3. **A test checks the result or the effect of a function, not only that it throws nothing,** because a function that does nothing throws nothing either.
   Where there is neither, as with an `Assert` function, the call stands alone, and the name of the test says what is accepted.
4. **A test that expects an error names its message or its ID,** because it otherwise passes for any error, a misspelled name in the test included.
5. **A list is compared with `Should-BeCollection`.**
   A test on whether a function returns a list, one value or nothing passes the value with `-Actual`, because the pipeline makes a list with one element and the element the same.
   A list of numbers, such as the bytes of a file, is expected as `[object[]]`, because the assertion of Pester stops with an error of its own on `[byte[]]` and `[int[]]`.
6. **A text whose capital letters matter is compared with `-CaseSensitive`,** because `Should-Be` and `Should-BeString` take `A` and `a` for the same.
   `Should-Be` also takes the text `'1'` for the number 1.

## Mocks and skips

1. **A mock for a module has `-ModuleName`.**
   `InModuleScope` stands inside a block of a test and only for something that the module does not export, because a test inside the module still passes when nobody can call the function from outside.
   A mock looks into `$PesterBoundParameters` for a parameter that not every call passes, because the variable does not exist in the other calls.
   A mock does not reach into a parallel runspace either, such as `ForEach-Object -Parallel`, so the test gives the code something real there, for example a small server on the computer itself.
2. **In a mock that a started script calls, `$script:` is the scope of that script and not of the test file,** so the two share a value through a list or a hashtable.
   A variable in `BeforeEach` overwrites a key of `-ForEach` with the same name, also with other capital letters.
3. **A test is skipped with `-Skip:` and a condition, never without one and never as a comment,** because a test that is switched off for good never comes back.
   `Set-ItResult` is for a condition that only the test finds out, and has `-Because`.
