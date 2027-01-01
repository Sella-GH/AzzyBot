---
title: PowerShell pitfalls
type: rules
summary: Where PowerShell gives a wrong result without an error, in values, lists, hashtables, errors, programs and files, and what to write instead.
audience: [agent, human]
last_reviewed: 2026-12-26
status: current
---

# PowerShell pitfalls

Each of these mistakes looks right and most of them raise no error, so neither strict mode nor the analyser finds them.
The rules for the code are in [PowerShell code](300-powershell-code.md).

## Names and values

1. **Give a value of your own another name than `$host`, `$args`, `$input`, `$error` and `$matches`,** which are automatic variables.
2. **Write `"${file}:12"` where a colon or a letter follows a variable, and `"$($file.Name)"` for a property,** because `"$file:12"` is read as a variable of the scope `file` and gives an empty text.
3. **Compare with `$null` where `0`, an empty text or an empty list is a valid value,** because `if ($value)` is false for each of them.
   The texts `'0'` and `'false'` count as true, and so does an environment variable that was set to `$false`.
4. **Ask `$PSBoundParameters.ContainsKey` whether a parameter was given,** because a `[string]` parameter is never `$null`.
   Copy the table into a variable first where a script block reads it that a function or `&` runs, because such a block has a `$PSBoundParameters` of its own, which is empty.
5. **Put brackets around what belongs together where `-f`, `??`, `-band`, `-bor`, `-join`, `-split` or a comma stands beside another operator,** because the order differs from other languages: `@('a', 'b' + 'c')` has three elements.
6. **Never write `-is [pscustomobject]`,** which is true for nearly every value that comes out of a command.
   `[System.Management.Automation.PSCustomObject]` tells an object of our own or of JSON from a text, a number and a list.
7. **Set an environment variable with `$env:NAME` or `Set-Item -LiteralPath "Env:$name"`,** because `SetEnvironmentVariable` takes `$null` for an empty text and leaves an empty variable behind.
8. **Convert a text from a file or a program before you compare or add it,** because `'10' -lt '9'` is true between two texts, and `+` puts them side by side.
   Refuse an empty text first, because `[int]''` is 0, and so is `'' -as [int]`.
   Compare what comes out of `-as` with `$null` before you use it, because it gives `$null` for a text that it cannot convert.
9. **Take whole parts with `[math]::Floor`,** because `[int]` rounds: `[int]3.5` is 4, and `[int]2.5` is 2.

## Lists and hashtables

1. **Put `@(...)` around the call before you index or count the result of a function,** because a list with one element is returned as the element.
2. **Check the length before a range with a computed end,** because a range runs backwards when its end is smaller than its start, and `$a[0..-2]` is not everything but the last element.
   Compare the result of `IndexOf` with -1 before you use it, because -1 is the last element.
3. **Use a loop where a method or property is not meant for each element,** because one behind a list runs on all of them.
4. **Ask `-notcontains` whether a list lacks a value,** because a comparison with a list on its left returns the elements that fit: `if ($lines -notmatch 'ok')` is true as soon as one line lacks it.
5. **Go through a hashtable with `$table.GetEnumerator()` or `@($table.Keys)`,** because a loop over the table itself runs once.
6. **Take `.Clone()` for a copy that shall change alone,** of a hashtable and of a list, because an assignment gives the same object a second name.
7. **Use `[ordered]@{}` or `[pscustomobject]@{}` for what goes into a file,** because the order of a plain `@{}` changes with each start of PowerShell.
8. **Count a table whose keys come from a file with `.psbase.Count`,** because a key named `count` hides the member.
   A table from `ConvertFrom-Json -AsHashtable` also tells capital letters apart, unlike `@{}`.
9. **Do not add two tables with a common key,** because `+` ends with an error there.
10. **End each branch of a `switch` with `break` where its conditions can overlap,** because every branch that fits runs.
    `break` and `continue` in a `switch` end only the `switch` and never the loop around it.
11. **Sort what goes into a file, a hash or a comparison with `-Culture 'en-US'`,** because `Sort-Object` otherwise follows the language of the system.
    Keep paths and keys that differ only in capital letters apart with `-CaseSensitive`, because `-Unique` otherwise drops one of them.
    Add `-Stable` where the order from before still matters, because equal elements can otherwise change places.
12. **Remove the empty elements of `-split` before you count the parts or use them as a list,** as with `-ne ''`, because a separator at an end or beside another one gives one, and so does an empty text.
    They stay where the empty line counts, as for line numbers.
13. **Name the number of parts where a text is split into a fixed number of variables, as in `-split '=', 2`,** because the last variable otherwise gets a list when the separator comes again.

## Output and data

1. **Send a program whose output nobody needs to `Out-Host` or into a variable,** because a function returns everything that it does not capture.
   `$LASTEXITCODE` stays set.
2. **Give `ConvertTo-Json` a `-Depth`,** because it otherwise writes two levels and turns the third into the name of its type.
3. **Read JSON that is written back, or whose time is compared as text, with `-DateKind String`,** because a time otherwise becomes a local one and changes with the time zone of the machine.
   A text becomes a time with a cast, because `-as` follows the language of the system.
4. **Ask an XML file that can have a namespace for `local-name()`,** as in `//*[local-name()='dependency']`, because a plain path finds nothing there and says nothing.
5. **Give `Compare-Object` the parameter `-Property` for objects and `-CaseSensitive` for names of files and keys,** because objects are otherwise compared by their text, which is often the same for all of them.

## Errors

1. **Write `break` and `continue` only in a loop or a `switch` of the same function.**
   `ForEach-Object` and `Where-Object` are no loops, and a `break` there ends the whole script with exit code 0.
   `return` ends the current item.
2. **Set a variable to `$null` before a `try` in a loop that assigns it,** or leave the round in the `catch`, because the value of the round before is still there after a failure.
3. **Keep a calculation that can fail out of a column of `Select-Object` or `Format-Table`,** because its error is swallowed and the column stays empty.
   `ForEach-Object` with `[pscustomobject]@{}` reports it.
4. **Read a property of a runtime object that can throw only when its condition is met,** such as `ExitCode` after `WaitForExit()`, because PowerShell gives `$null` instead of the error.
5. **Match an error ID or a message that the script writes itself,** because PowerShell and its runtime translate their own messages into the display language.

## Native programs

1. **Call a script with `&` and a hashtable from a running session to pass a list,** because `pwsh -File` passes a list as one string and reads a value that starts with `-` as a parameter.
2. **Take a path for a program from `Join-Path` or `[System.IO.Path]::GetFullPath()`,** because some programs on Windows do not take a `/`.
   Git is the exception, which prints and takes `/` on every system.
3. **Put `@(...)` around a program in front of `Select-Object -First`,** because a program that is stopped early sets no exit code, and `$LASTEXITCODE` is then the one of an earlier program.
4. **Put double quotes around an argument that is put together from parts,** as in `"$(Get-Root)/docs"`, because `$(Get-Root)/docs` arrives as two arguments.
   One with braces stands in single quotes, such as `'stash@{0}'`.
5. **Put an argument that can hold `*`, `?` or `[` in quotes at the call, or start the program through [ProcessRunner.psm1](../../scripts/ProcessRunner.psm1), and never pass it in a list with `@`,** because PowerShell replaces it with the names of files on Linux and macOS.

## Files

1. **Give `Get-ChildItem` and `Get-Item` the switch `-Force` where a folder can hold a file with a dot in front, and `Remove-Item` on a folder always,** because such a file is hidden on Linux and macOS and is left out there without a word.
2. **Create the target folder before you copy several files into it,** because without it each file replaces the one before under the name of the folder.
3. **Never delete with `-Exclude`,** which spares nothing in a subfolder.
   Take a list from `Get-ChildItem` instead.
4. **Do not use `New-Item -ItemType File -Force` on a file that may exist,** because it empties the file.
5. **Join the lines of a command yourself and write them with `[System.IO.File]::WriteAllText`,** because `Set-Content` changes the line endings and can join the lines.
6. **Download a module as a file and compare its SHA-256 before you unpack it, as [PinnedModule.psm1](../../scripts/PinnedModule.psm1) does,** because `Install-PSResource` compares the package with no hash of yours, so nothing shows that it is the reviewed one.
7. **Give a method of the runtime an absolute path,** because it does not know the location of PowerShell and reads a relative path from the folder where the process started.
   `Resolve-Path` makes a path absolute, and its `ProviderPath` also holds for a drive of PowerShell, which the runtime does not know.
8. **Check a path that can be empty before `Set-Location` or `Push-Location`,** because without `-LiteralPath` `Set-Location` then goes to the home folder, and `Push-Location` stays where it is, both without an error.
9. **Make a Git repository for a Pester test inside `Describe`, and never in a `BeforeAll` at the top of the file,** because Git writes its objects read-only, and on Windows the teardown then fails.
