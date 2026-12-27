---
title: The check of the PowerShell scripts
type: reference
summary: What Test-PowerShell.ps1 checks and formats, its parameters and exit codes, our own rules, the pinned modules and the rules that are off.
audience: [agent, human]
covers: [scripts/Test-PowerShell.ps1, scripts/PowerShellCheckScope.psm1, scripts/PowerShellRule*.psm1, scripts/PowerShellParameterName.psm1, scripts/PinnedModule.psm1, scripts/tool-pins.json, PSScriptAnalyzerSettings.psd1]
last_reviewed: 2026-12-26
status: current
---

# The check of the PowerShell scripts

[scripts/Test-PowerShell.ps1](../../scripts/Test-PowerShell.ps1) runs [PSScriptAnalyzer](https://github.com/PowerShell/PSScriptAnalyzer) with [PSScriptAnalyzerSettings.psd1](../../PSScriptAnalyzerSettings.psd1) over the scripts of the repository and checks their format.
The rules for writing a script are in the [handbook](../000-handbook/170-powershell.md).

```bash
pwsh scripts/Test-PowerShell.ps1
pwsh scripts/Test-PowerShell.ps1 -Fix
pwsh scripts/Test-PowerShell.ps1 -All
```

## What it does

| Subject | Fact |
|---|---|
| Files | The `*.ps1`, `*.psm1` and `*.psd1` files that [a change touches, or all of them](#which-files-are-analysed). A repository without one passes |
| Findings | Every severity fails, printed as `<path>:<line>: [<rule>] <message>`. A script that does not parse is a finding too, with the ID of the parser error as the rule |
| Format | `Invoke-Formatter` with the same settings must change no file |
| `-Fix` | Rewrites the files that the formatter would change instead of failing on them, among the files that are analysed, and only after it has checked each of them. Each file keeps its line endings. The rewritten files are then analysed again, so the run reports and fails only for what is still there |
| `-Path` | The root of another checkout, whose own settings file is used and whose files are all analysed. [Our own rules](#our-own-rules) are those beside the script |
| `-Base` | A commit or a ref to compare with. Without it `origin/main`, or the local `main` in a repository without a remote |
| `-All` | Analyses every file |
| Exit code | 0 without a finding, 1 with findings or files to format, 2 when the check could not run |

## Which files are analysed

A run analyses and formats the files that differ, in the working tree, from the merge base of `HEAD` with the base: committed, staged, unstaged, and untracked ones that are not ignored.
A renamed file counts under its new name.
An analysis of every file takes long, and a file that nothing changed gets the same findings as before.

Every file is analysed when one of these holds:

- `-All` is given.
- No base or no merge base is found, or git cannot list what differs.
- Nothing differs from the base, as on `main` itself, because nothing then says which files you mean.
- What judges the files differs: `PSScriptAnalyzerSettings.psd1`, the script, a module that it loads itself or through others, or the pin of PSScriptAnalyzer in [scripts/tool-pins.json](../../scripts/tool-pins.json).
  [The test graph](090-choice-of-the-script-tests.md#the-test-graph) says what the script loads.
- `-Path` names a repository that does not hold the script, because a change of the rules beside the script does not show there.

The first line of the output says which files are analysed, with the reason when it is every one, and the last one how many of how many files that were.
[scripts/PowerShellCheckScope.psm1](../../scripts/PowerShellCheckScope.psm1) makes the choice.

## The rules

| Rules | State |
|---|---|
| The default rules of PSScriptAnalyzer | On, except those that the settings file switches off |
| [Our own rules](#our-own-rules) | On, for what no rule of PSScriptAnalyzer finds |
| [One type for each parameter name](#one-type-for-each-parameter-name) | On, over all files at once, also those that are not analysed |
| Braces on their own line, four spaces, consistent whitespace, correct casing, no semicolon at the end of a line, single quotes for a constant string, `-not` instead of `!`, sound parameter sets and pipeline parameters, parameters in a `param` block and not behind the name, syntax of PowerShell 7.6 | On in the settings file, because they are off by default |
| The rules that are off | Each one stands with its reason in [PSScriptAnalyzerSettings.psd1](../../PSScriptAnalyzerSettings.psd1) |

A finding of any rule that does not apply is suppressed in the function with `[Diagnostics.CodeAnalysis.SuppressMessageAttribute]` and a `Justification` that holds the reason and the date, never by switching the rule off for every script.

## Our own rules

[scripts/PowerShellRules.psm1](../../scripts/PowerShellRules.psm1) reports breaches of the PowerShell pages as custom rules of the analyser.
It exports one function that calls every rule, because one function for each rule makes the run several times as long.
The modules `scripts/PowerShellRule*.psm1` hold the rules by topic, each as a function `Find-<Rule>Finding`.
A rule that throws stops the check with exit code 2, and so does a checkout in a folder with `[` or `]` in its path, where PSScriptAnalyzer would pass over our own rules without a word.

| Rule | Reports | Why |
|---|---|---|
| `AvoidCommaReturn` | `return , $x`, `, $x` as a statement of a function, `Write-Output -NoEnumerate` and a `WriteObject` that does not enumerate | [Output](../000-handbook/300-powershell-code.md#output) |
| `AvoidConsoleOutput` | `[Console]::Out`, `[Console]::Write` and `[Console]::WriteLine` | [Output](../000-handbook/300-powershell-code.md#output) |
| `AvoidEnvironmentMethod` | `SetEnvironmentVariable` for the process | [Names and values](../000-handbook/320-powershell-pitfalls.md#names-and-values) |
| `AvoidErrorSign` | A read of `$?` or `$Error` | [Errors](../000-handbook/300-powershell-code.md#errors) |
| `AvoidLineContinuation` | A backtick at the end of a line | [Statements](../000-handbook/300-powershell-code.md#statements) |
| `AvoidLooseLoopControl` | `break` or `continue` with no loop and no `switch` in the same block | [Errors](../000-handbook/320-powershell-pitfalls.md#errors) |
| `AvoidNestedAssignment` | An assignment inside an expression or a condition, and a chain of them. The head of `for` and the condition of `while` and `do` may hold one | [Statements](../000-handbook/300-powershell-code.md#statements) |
| `AvoidOutNull` | A pipe into `Out-Null` and a cast to `[void]` | [Output](../000-handbook/300-powershell-code.md#output) |
| `AvoidOwnType` | A class or an enumeration | [Modules](../000-handbook/170-powershell.md#modules) |
| `AvoidPipedList` | A variable, a member or brackets straight in front of `ForEach-Object`. One command in brackets and `-Parallel` are allowed | [Lists and objects](../000-handbook/300-powershell-code.md#lists-and-objects) |
| `AvoidPipelineChain` | `&&` and `\|\|` | [Native programs](../000-handbook/300-powershell-code.md#native-programs) |
| `AvoidReadHost` | `Read-Host` | [A script asks nothing](../000-handbook/170-powershell.md#parameters) |
| `AvoidShortObjectType` | `-is` and `-isnot` with `[pscustomobject]` or `[psobject]` | [Names and values](../000-handbook/320-powershell-pitfalls.md#names-and-values) |
| `AvoidSkipCertificateCheck` | `-SkipCertificateCheck`, also as the key of a hashtable | [Web calls](../000-handbook/300-powershell-code.md#web-calls-and-security) |
| `AvoidTextMethod` | A call of `StartsWith` or `EndsWith` | [Paths and texts](../000-handbook/300-powershell-code.md#paths-and-texts) |
| `AvoidTypographicQuote` | A typographic quotation mark anywhere in a file | [Statements](../000-handbook/300-powershell-code.md#statements) |
| `UseCatchType` | A `catch` without a type, or with `Exception`, `SystemException` or `RuntimeException`, that neither throws nor holds a comment. The last block of a started script is allowed | [Errors](../000-handbook/300-powershell-code.md#errors) |
| `UseCmdletBinding` | A function with parameters, and a started script with a `param` block, without `[CmdletBinding()]` | [Parameters](../000-handbook/170-powershell.md#parameters) |
| `UseExportList` | A module that does not end with one `Export-ModuleMember -Function` without a wildcard | [Modules](../000-handbook/170-powershell.md#modules) |
| `UseIntegerExitCode` | `exit` with something else than a number, `$LASTEXITCODE` or a variable of the type `[int]` | [The exit code](../000-handbook/300-powershell-code.md#errors) is a number |
| `UseJsonDepth` | `ConvertTo-Json` without `-Depth` | [Output and data](../000-handbook/320-powershell-pitfalls.md#output-and-data) |
| `UseLiteralPath` | A cmdlet with `-LiteralPath` that gets a variable, an expression or a text with a variable through `-Path`, `-FilePath` or by position. `Split-Path` only with `-Resolve` | [Paths and texts](../000-handbook/300-powershell-code.md#paths-and-texts) |
| `UseNamedError` | `Should-Throw` without `-ExceptionMessage` and `-FullyQualifiedErrorId` | [Assertions](../000-handbook/310-powershell-tests.md#assertions) |
| `UseNamedParameter` | A started script with parameters without `PositionalBinding = $false` | [Parameters](../000-handbook/170-powershell.md#parameters) |
| `UseNativeErrorAction` | A module or a started script that calls a program and does not set `$PSNativeCommandUseErrorActionPreference = $true` at its top, and a function that reads `$LASTEXITCODE` without setting it to `$false` | [The exit code is checked](../000-handbook/170-powershell.md#version-and-form) |
| `UseNonInteractive` | `pwsh` with a script or a text, or a list of its arguments, without `-NoProfile` and `-NonInteractive` | [Native programs](../000-handbook/300-powershell-code.md#native-programs) |
| `UseOperatorBrackets` | `-f`, `??`, `-band`, `-bor`, `-bxor`, `-join`, `-split` or a comma beside another operator without brackets | [Names and values](../000-handbook/320-powershell-pitfalls.md#names-and-values) |
| `UseOutputsHelp` | An exported function whose `[OutputType()]` is `[pscustomobject]`, also as a list, without `.OUTPUTS` in its help | [Help texts](../000-handbook/170-powershell.md#help-texts) |
| `UseOutputType` | A function without `[OutputType()]` that has a `return` with a value, or a statement that is a variable, a literal, a hashtable, a cast or an operation | [Names](../000-handbook/170-powershell.md#names) |
| `UseParameterType` | A parameter of a function or a started script without a type | [Parameters](../000-handbook/170-powershell.md#parameters) |
| `UseRequiredVersion` | A started script without `#Requires -Version 7.6` or newer | [Version and form](../000-handbook/170-powershell.md#version-and-form) |
| `UseScriptHelp` | A started script without a help that PowerShell finds, and a parameter without a description | [Help texts](../000-handbook/170-powershell.md#help-texts) |
| `UseShortLine` | Code behind column 120, outside the tests. A comment may go on, and so may one text with only closing brackets, commas and semicolons behind it, or with an opening brace or a pipe that ends the line | [Statements](../000-handbook/300-powershell-code.md#statements) |
| `UseStrictMode` | A module, a started script or a `TestHelpers.ps1` without strict mode and `Stop` at its top, and a test that does not load `TestHelpers.ps1` in `BeforeAll` | [Version and form](../000-handbook/170-powershell.md#version-and-form) |
| `UseStrictPattern` | A `[ValidatePattern()]` with `$` at its end, `\d` or `\w` | [Parameters](../000-handbook/170-powershell.md#parameters) |
| `UseWebTimeout` | A web call without `-ConnectionTimeoutSeconds` and `-OperationTimeoutSeconds` | [Web calls](../000-handbook/300-powershell-code.md#web-calls-and-security) |

A `*.ps1` file that is no `*.Tests.ps1` and lies in a folder named `tests`, or below one, counts as loaded with a dot-source.
Every other one counts as a started script.
`AvoidPipedList`, `AvoidTextMethod`, `UseCatchType` and `UseLiteralPath` read modules and started scripts, `UseOutputsHelp` reads modules, and none of them reads a test.

The rules read one file and never run it, so they miss or allow these:

- A program, a `pwsh` or the arguments of one that a variable holds, and a program with a hyphen or a path in its name.
- A name that is an alias on the system that checks, such as `sort` on Windows, which counts as the alias.
- A splatted hashtable that the same function does not show, which counts as holding what is missing.
- A pattern, a target of `SetEnvironmentVariable` or a list of exported names that only the run knows.
- A started script without a `param` block, which `UseCmdletBinding` lets be.
- A statement without `return` whose value comes from a command, a method, a property, an index, `@()`, `$()` or brackets, which `UseOutputType` does not count, because it may write nothing.
- A `return` inside a script block, and whether the type in `[OutputType()]` is the right one.
- A path that a splatted hashtable or the pipeline hands to a cmdlet, and an alias of a cmdlet or a shortened name of a parameter, which `UseLiteralPath` does not know.
- A value that holds a text with `*` or `?`, which `UseLiteralPath` takes for a pattern of the script.
- A method name that a variable holds.
- An element of a list, a range, a list written with commas or a cast in front of `ForEach-Object`, and whether the one command in brackets streams.
- Whether the comment in a `catch` gives a reason, and a `catch` that throws on one path and swallows on another.
- Whether `.OUTPUTS` names the members, and a function whose `[OutputType()]` is another type, such as `[object[]]` or `[hashtable]`.

A finding is suppressed with the attribute of [the other rules](#the-rules), with the name from the table, in a function or in the `param` block of a script.
The `ExcludeRules` of the settings file do not reach our own rules.

## One type for each parameter name

A rule of the analyser sees one file, so the script compares the parameters of all files itself, also of those that it does not analyse, with [scripts/PowerShellParameterName.psm1](../../scripts/PowerShellParameterName.psm1).
It reports `UseOneParameterType` at each place whose type is not the most common one of its name, and at every place when no type is the most common one.
The message names each type with one place of it.
A name with two types means two things or has a wrong type ([Names](../000-handbook/170-powershell.md#names)).

- The parameters of functions and started scripts count, and those of script blocks do not.
- Folders named `tests` are left out, because a helper of a test takes what its test needs.
- Types are compared by what they resolve to, so `[int]` and `[System.Int32]` are one, and so are `[pscustomobject]` and `[psobject]`.
  A type that is not loaded is compared by what the file writes.
- A file that does not parse and a parameter without a type are left out.
- A place is suppressed with the attribute of [the other rules](#the-rules), the parameter name as its second argument, on the function or the `param` block of the script.
  A suppressed place takes no part in the comparison.

## The pinned modules

[scripts/tool-pins.json](../../scripts/tool-pins.json) names the version of PSScriptAnalyzer and of [Pester](https://pester.dev/), so that every machine reports the same findings.
It names the SHA-256 of the package of each as well, so that no other package is installed than the pinned one.
[scripts/PinnedModule.psm1](../../scripts/PinnedModule.psm1) reads it.
An installed module of the pinned version is used as it is, and its files are not checked.
A missing one is downloaded from the PowerShell Gallery as a file, compared with the SHA-256 and unpacked into the module folder of the current user, without the files that only the package format needs.
The folder of the version appears only when it is complete, so a broken run leaves no half module, and several runs can install at once.
A failed download skips the step of the local check, and another SHA-256 fails it.

## Why it starts other processes

PSScriptAnalyzer 1.25 runs its rules on parallel tasks that share state, so a run fails or hangs now and then.
The script therefore works in child processes of `pwsh`, each with `DOTNET_PROCESSOR_COUNT=1` and a limit of five minutes.
It tries each of them up to five times while it crashes or hangs.
A finding is a result and never repeated.
The rule `PSUseCorrectCasing` runs on its own after the others, because it reads the parameters of commands from a cache that they share, and crashes when another rule uses it at the same time ([issue 1708](https://github.com/PowerShell/PSScriptAnalyzer/issues/1708)).

[Pull request 2206](https://github.com/PowerShell/PSScriptAnalyzer/pull/2206) of PSScriptAnalyzer corrects the fault, and no release has it yet (2026-12-26).
The pull request that brings the first release with it removes the variable, the time limit, the repeats and the run of its own for `PSUseCorrectCasing`.
A check that could not run has rewritten no file, unless only the second analysis of `-Fix` failed, and the output then names each rewritten file.

The analyser loads our own rules again for each file, which more than doubles the time of a run.
So the script divides the files to analyse among as many processes as half of the processors, eight at most and never more than there are files, and prints the results in the order of the files.
