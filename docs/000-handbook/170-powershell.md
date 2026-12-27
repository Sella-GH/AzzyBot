---
title: PowerShell rules
type: rules
summary: The PowerShell version, the form of a script, names, parameters, help texts, modules, and the analyser and formatter with one settings file and its suppressions.
audience: [agent, human]
covers: [PSScriptAnalyzerSettings.psd1, scripts/Test-PowerShell.ps1]
last_reviewed: 2026-12-26
status: current
---

# PowerShell rules

These rules apply to every `*.ps1`, `*.psm1` and `*.psd1` file of the repository, and say what a script, a function and a module look like.
What the code inside them does is in [PowerShell code](300-powershell-code.md), and there are pages for [the tests](310-powershell-tests.md) and [the pitfalls](320-powershell-pitfalls.md).
[Test-PowerShell.ps1](../../scripts/Test-PowerShell.ps1) checks the files that a change touches, or all of them with `-All`, and `-Fix` formats them.

## Version and form

1. **A script that is started states `#Requires -Version 7.6`,** the oldest version with long support, because an older one gets no security updates any more.
   Windows PowerShell 5 then stops with a clear message instead of failing halfway.
   The number moves on when the support of that version ends.
2. **Every script, module and test runs with `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`,** so a typing error in a name or a failed command ends the work.
   A module sets both itself, because the strict mode of a script does not reach the modules that it imports.
   A test gets both from [the file that it loads](310-powershell-tests.md#the-form-of-a-test-file).
   `Latest` stands there and no number, so that a new check of PowerShell reaches every script at once, and the tests show what it breaks.
3. **The first error ends a script,** because half a result that looks complete is worse than a stop.
   A check that has to report everything returns its findings as objects, and a finding is no error.
4. **The exit code of a native command is checked,** because a failed one does not stop a script by default.
5. **A script runs on Windows, macOS and Linux** unless its work exists only on one of them, because a contributor or a runner may use any of them.
   It joins paths with `Join-Path` and hard-codes no drive or user.
   Its tests run on two systems before a merge, on the machine of the author and on Linux, because a fault of one system does not show on the other.
   [The local check](../500-operations/080-script-tests-on-linux.md) does both.
   They run on macOS too when the script does something that differs there.
6. **The name of a file, a folder or a module has the same capital letters as on the disk,** because Linux tells them apart, and the mistake never shows on Windows.
7. **No experimental feature and no preview** of PowerShell or of a module, because its next release may change it, and the script then stops working without a change in the repository.
8. **A script takes the current time from a `TimeProvider`, such as `[System.TimeProvider]::System.GetUtcNow()`, never from `Get-Date`,** because a `TimeProvider` returns a `DateTimeOffset`, which names the same moment on every machine.
   Where a test needs a fixed time, the time is a parameter with this default.

## Names

1. **A function has an approved verb and a singular or plural noun that says what it handles,** so a caller knows what it does without reading it.
   The noun is specific enough that no other module has the function, and a prefix is one way to get there.
2. **The verb follows its description on the page of the [approved verbs](https://learn.microsoft.com/powershell/scripting/developer/cmdlet/approved-verbs-for-windows-powershell-commands),** because a caller takes the behaviour from it.
   `Invoke`, for example, waits for the end, and `Start` does not.
3. **A function does what its verb says and nothing else.**
   A `Get`, `Find` or `Test` changes nothing, because a caller has to be able to call it without a second thought.
4. **A `Test` function returns `[bool]`,** so that it can stand in an `if`.
   One that throws when something is wrong is called `Assert`, because `if` would take its missing answer for a no.
5. **A function that returns something states its type with `[OutputType()]`, and one that returns nothing leaves it out,** so a caller and the editor know what comes back without reading the body.
6. **Functions and their parameters start each word with a capital letter, and a variable and the parameter of a small script block start in lower case,** so a parameter is never taken for a variable of the function.
7. **The current object is `$_` and never `$PSItem`,** because two names for one thing make a search incomplete.
8. **A parameter has the name that the commands of PowerShell use, such as `Path`, `Name`, `Uri`, `Force` and `Recurse`, in the singular,** so a caller guesses it right.
   `Root` is the folder of the repository.
9. **One name means one thing and has one type in a repository,** because a reader takes both from one function to the next.
   A list has the plural where the single value exists too, such as `Paths` beside `Path`.

## Parameters

1. **Parameters stand in a `param` block and never behind the name of a function,** because only a block takes attributes such as `[CmdletBinding()]`, and every function then has one form.
2. **Every function with parameters and every started script has `[CmdletBinding()]`,** because a call with a wrong name otherwise runs with an empty value.
3. **Every parameter has a type, `[object]` where anything may come,** so that the missing limit is visible.
4. **A started script takes its parameters only by name, with `[CmdletBinding(PositionalBinding = $false)]`, and states a `Position` where it wants one,** because a value without a name otherwise lands in whatever parameter stands at its place.
5. **The check of a single value is a validation attribute** such as `[ValidateSet()]`, `[ValidateRange()]` or `[ValidatePattern()]`, because it stands beside the parameter and works before the first line runs.
   `throw` is for a combination of values.
   A value that becomes part of a path or is compared with its capital letters has `IgnoreCase = $false` in its `ValidateSet`, which otherwise passes the text on as it was typed.
   A pattern ends with `\z` and names its characters as in `[0-9]`, because `$` also fits in front of a last line break, and `\d` and `\w` fit the digits and letters of every script.
6. **An option of the caller is a `[switch]`, which is off by default and has no default value,** and the code reads its value and not whether it was given, because another script hands it on as `-Fix:$Fix`.
   A mandatory `[bool]` is allowed where the caller has to hand on a state, because a forgotten switch means "no" without an error.
7. **Each parameter set beside the default one has a mandatory parameter of its own,** because PowerShell otherwise cannot tell which set is meant, and the error comes only when somebody calls it.
8. **An attribute stands in front of the type,** because behind it the check sees the value before it is converted and refuses one that is right.
9. **A script asks nothing.**
   It stops with an error that names what is missing, and a switch `-Force` overrides a protection, because a script that waits for an answer hangs in a workflow.
10. **A started script supports `-WhatIf` when it changes something outside the clone that Git cannot bring back.**
   It asks `$PSCmdlet.ShouldProcess` itself before it calls a function of a module, a program or a method of the runtime, because none of them learns of `-WhatIf`.
   It never sets `ConfirmImpact = 'High'`, because PowerShell would then ask.
11. **A function takes input from the pipeline only when a caller pipes into it,** because an unused way in has to be tested too.
   It then has a `process` block and reads the parameter there, because without the block it handles only the last object.

## Help texts

1. **An exported function and a script have a comment-based help with a synopsis.**
   A function that only its own file calls needs none, because its name and its caller explain it.
2. **A blank line stands between `#Requires` and the help of a script,** because `Get-Help` finds nothing without it.
3. **The synopsis of a function that does something starts with a verb, and that of a function that only returns something names what it returns.**
   Neither repeats the name of the function, because that tells the reader nothing new.
4. **An exported function that returns an object of our own has `.OUTPUTS` after its synopsis or description, which names the members,** because `[OutputType([pscustomobject])]` names none of them.
   A few words follow a name that does not explain itself, as in `System.Management.Automation.PSCustomObject with ExitCode, Output and Error.`
   The members stand only there, so the synopsis says in short what comes back.
   A function that returns only texts, numbers, Booleans or a type of the runtime needs no such section.
5. **A started script describes each parameter, and a function in a module only one whose name and type do not say what it takes,** because "The path of the file" above `$Path` repeats the name.
6. **A script that a person starts has an example for each usual way to call it,** which can be copied and run from the root of the repository, with the path of the script and the full names of its parameters.
   A function in a module has none, because its callers and tests are examples that cannot go out of date.

## Modules

1. **A module imports what it needs at its top, by a path from `$PSScriptRoot`,** so its first lines show what it depends on.
   It loads other code only with `Import-Module` and never with a dot-source, because a dot-sourced file puts all its names into the module.
2. **A file that is dot-sourced has no `param` block,** because the block empties the variables of the same name where the file is loaded.
3. **A module ends with one `Export-ModuleMember -Function` that names each function,** without a wildcard, so a reader sees what others may call and a helper stays free to change.
4. **Outside its functions a module only sets constants.**
   It reads no file, starts no program and uses no network, because every test that loads it would do that work, and a failure there looks like a missing function.
5. **A module has no manifest,** because it is loaded by its path and never published, so nobody reads a version, an author or a list of files.
6. **No class and no enumeration of our own,** because `Import-Module` does not load them, and a changed class needs a new session.
   A function returns a `[pscustomobject]`, and `[ValidateSet()]` limits a value to a list.

## Analyser and formatter

1. **[PSScriptAnalyzerSettings.psd1](../../PSScriptAnalyzerSettings.psd1) is the only place that switches a rule of the analyser on or off.**
   The check, the pull request and the editor read it, so all of them report the same.
   What no rule of the analyser finds is one of [our own rules](../500-operations/020-powershell-check.md#our-own-rules), which only the check runs.
2. **Every severity fails, *Information* too,** because a finding that may stay is soon one of many.
3. **The default rules are on, except those that the settings file excludes,** each with its reason beside it, so that nobody switches one off without saying why.
4. **Braces stand on their own lines and the indentation is four spaces,** and a block on one line may stay on it, so that every file reads alike.
5. **Double quotes stand only around a text that needs them,** so that they always announce a value that is filled in.
6. **The analyser runs only through the script of the repository.**
   Version 1.25 of PSScriptAnalyzer shares state between parallel rules without a lock and now and then hangs or crashes, so the script runs it in a child process and repeats a crashed run ([issue 2229](https://github.com/PowerShell/PSScriptAnalyzer/issues/2229)).
7. **A changed style rule changes the matching setting of the editor in the same pull request,** which stands under `powershell.codeFormatting` in `.vscode/settings.json`.
   The editor formats a file when it saves it, and the check would then refuse the result.
8. **A finding is fixed in the code,** because a suppression also hides the next finding in its scope.
   A suppression covers one function or one name, and its `Justification` holds what [every suppression carries](050-writing-style.md#comments):

   ```powershell
   [CmdletBinding()]
   [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', 'Version', Justification = 'The script block below reads it, which the rule does not follow (2026-12-23).')]
   param([string]$Version)
   ```
