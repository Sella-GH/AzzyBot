---
title: PowerShell code
type: rules
summary: How PowerShell code handles lists, output, conditions, paths, texts, errors, native programs, web calls, generated code and speed, each rule with its reason.
audience: [agent, human]
covers: [scripts/ProcessRunner.psm1]
last_reviewed: 2026-12-25
status: current
---

# PowerShell code

These rules say what the code inside a script or a function does.
The form of scripts, functions and modules is in the [PowerShell rules](170-powershell.md).

## Lists and objects

1. **A function that takes input from the pipeline, or that reads a source which takes long, writes each object at once.**
   Every other function may collect its result and return it, because its caller waits for the whole list anyway.
2. **A filter stands as far left as it can,** first as a parameter of the command that reads, then as `Where-Object` before a sort or a conversion, so that only what is needed is read.
3. **A list that one loop fills is that loop, assigned, as in `$names = @(foreach ($file in $files) { $file.Name })`,** because `+=` copies the whole list for each element.
4. **A list that several places fill is a `System.Collections.Generic.List[T]` with the type of its elements, never an `ArrayList`,** whose `Add` returns a number that lands in the output of the function.
5. **A list that is there already goes through a `foreach` statement, and a pipeline is for a short chain and for output that is read while it arrives,** because the statement names its element and hands no object from command to command.
   A chain that begins with `Where-Object` or `Sort-Object` is such a short chain.
   In the statement `return` ends the function and `continue` the round, unlike in the block of `ForEach-Object`.
6. **A search by name inside a loop uses a hashtable that is built before the loop, also for a short list,** because a search in the list goes through it once in every round.
   This is the one faster form that needs no [measurement](#speed).
   A key that is a path or a key of JSON needs a table that tells capital letters apart, such as `[System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)`, because `@{}` takes two such keys for one.
   `-in` and `-contains` stay for the question whether a list has a value.
7. **An object of the runtime comes from `[Type]::new()` and one of our own from `[pscustomobject]@{}`.**
   `New-Object` is only for `-ComObject`, because its arguments are harder to read.
8. **A text with many lines is a list of lines and one `-join`,** because each `+=` copies the whole text.
   For a few parts `+=` is fine.

## Output

1. **A function returns objects.**
   `Format-Table` and `Format-List` stand only at the end of a started script, because a caller finds none of the properties in what they return.
   An object goes into a file as JSON or as text that the script builds, never with `>` or `Out-File`, which cut it at the width of a line.
2. **`Write-Host` is for the person who watches a run:** the step, its state and the summary.
   A result that a caller or another program reads goes through `return` or `Write-Output`, because nobody can take it from the screen.
3. **What stops the work is a `throw`, and what lets it go on with a doubt is a `Write-Warning`,** so that a doubt does not look like any other line of the report.
   `Write-Verbose` is for whoever asks for it, and it replaces no comment.
4. **A long run writes one line for each step and no progress bar,** because the bar is gone when the run ends and the lines stay in the log.
5. **What a command returns and nobody needs is assigned to `$null`,** never piped into `Out-Null` or cast to `[void]`, because `$null =` stands at the start of the line, where a reader sees it.
6. **A function returns its list as it is, never with a comma in front as in `return , $list`,** because a caller that writes `@(...)`, as [every caller does](320-powershell-pitfalls.md#lists-and-hashtables), would get a list with one list in it.

## Statements

1. **An assignment is a statement of its own,** because a reader takes `=` inside an expression for a comparison.
   The one exception is a loop that reads until nothing is left.
2. **Many branches that compare one value are a `switch`, and branches that ask different questions are `if` and `elseif`,** so that the form shows which of the two it is.
3. **A text over several lines is a here-string,** because a quotation mark inside it then needs no escape.
4. **A script has only the straight quotation marks `'` and `"`,** because PowerShell also reads the typographic ones as quotation marks, so one inside a text ends it.
   A script that needs one writes it by its number, such as `[char]0x2019`.
5. **No backtick continues a line,** because a space behind it breaks the command, and nobody sees the space.
   A line breaks after a pipe, an operator or an open bracket, and many parameters go into a hashtable.
6. **No code stands behind column 120,** indentation included, because a reader otherwise scrolls to the side or misses the end of a condition.
   A file of the tests has no limit, because its long names and expected texts would only be broken up.
   A comment stays whole, and so does one text with nothing behind it but closing brackets, or an opening brace or a pipe that ends the line, because a break would tear it apart.

## Paths and texts

1. **A path from a variable goes to `-LiteralPath`,** because `-Path` and a value by position read `*`, `?` and `[` as a pattern, so a file such as `a[1].txt` is not found, or another one is taken.
   `-Path` stays for a pattern that the script writes itself.
   `Split-Path` reads only the text unless it has `-Resolve`, and takes no `-LiteralPath` beside `-Parent` or `-Leaf`.
2. **A text is compared with an operator, exactly with `-cmatch`, `^` for the start and `\z` for the end,** and with `-match` where the case does not count:

   ```powershell
   $path -cmatch '^docs/'
   $path -cmatch '\.md\z'
   $tag -cmatch "^$([regex]::Escape($prefix))"
   ```

   A prefix or another value from a variable goes through `[regex]::Escape()`, because its dot would otherwise fit every character.
   The end is `\z` and never `$`, which also fits in front of a last line break.
   This differs from the rules for other languages, because here a method without a named comparison, such as `StartsWith`, and `-like` both let an invisible character pass.
   `IndexOf` and `LastIndexOf` with a text get `[System.StringComparison]::Ordinal` for the same reason.
3. **A value in the replacement of `-replace` has each `$` doubled or stands in a script block,** because `$1` or `$&` inside it is otherwise taken for a part of the match:

   ```powershell
   $text -replace 'NAME', $value.Replace('$', '$$')
   $text -replace 'NAME', { $value }
   ```

## Errors

1. **A function reports a failure with `throw`,** which names the line where it happened.
   Nobody calls a function of ours with `-ErrorAction SilentlyContinue` or `Ignore`, because it would run on after its own `throw`.
   Use `try` and `catch` instead.
2. **The message names what failed, the value that it failed on and, where it is known, what to do next,** because the reader of a log has only this line.
   The value of [a secret](080-security.md#logs-and-messages) never stands in it.
3. **Where a script tells one failure from another, the failure has an ID** in capitalised words without spaces, such as `ToolUnknown`, and the script compares the ID, because the message changes and may be translated.
4. **A state that is expected, such as a missing file, is tested with a condition.**
   `try` is for what a condition cannot rule out, such as the network, because a `catch` takes every case and a condition says which one is meant.
5. **A `catch` names the type that it handles, and neither `Exception` nor `RuntimeException`,** because a broad one also takes a mistake in the block, such as a property that strict mode does not find, and passes it off as the expected failure.
   Without a type it is allowed in the last block of a started script, which reports whatever failed and ends with an exit code, and where it throws again.
   A `catch` that swallows an error says why in a comment.
6. **An error goes on with a bare `throw`, and a new one carries the original as its inner exception and its message in the text,** because a new text alone loses the type and the place of the cause:

   ```powershell
   throw [System.InvalidOperationException]::new("Reading $path failed: $($_.Exception.Message)", $_.Exception)
   ```

7. **A command that deletes in a `finally` or a clean-up has `-ErrorAction Continue`,** because its failure would otherwise replace the error of the work, and `SilentlyContinue` would hide that something is left over.
8. **A script reads neither `$?` nor `$Error`,** because an error ends the block anyway and a second sign for it can only disagree.
   What depends on a step stands in the same `try` as the step.
9. **A script uses `try`, `catch` and `finally`, and no `trap`,** because a `trap` acts on lines far away from it.
10. **`exit` stands only in a script that is started, with a code from 0 to 255,** because in a function it takes the decision away from the caller and from a test.
   A function that exists to end a step of a workflow may use it, and its help says so.

## Native programs

1. **A program is started by its name or with `&`,** which waits, returns the output, sets `$LASTEXITCODE` and keeps an argument with a space whole.
   `Start-Process` does none of it by default, and is for an address, a document or a window of its own.
2. **`Invoke-Process` of [ProcessRunner.psm1](../../scripts/ProcessRunner.psm1) starts a program whose streams are needed apart or whose text can hold more than ASCII,** such as a commit message or a path, because Windows otherwise reads that text in an old encoding and breaks it.
3. **No `&&` and no `||` in a script.**
   A chain looks as if it checked the exit code, and the script runs on after it.
   On a command line that a person types they are fine.
4. **A script is started with `pwsh -NoProfile -NonInteractive -File`,** because a profile changes what runs, and a question waits for an answer that nobody gives.
   Where `-Command` is needed, its text ends with `exit $LASTEXITCODE` or an `exit` of its own, because every other exit code than 0 and 1 is lost, and a later command hides a failure.
5. **A value from outside never goes to a `.cmd` or `.bat` file as an argument,** because `cmd.exe` reads it once more as a command line.
   It goes there through a file or an environment variable, once it is [checked](080-security.md#outside-input).

## Web calls and security

1. **No `-SkipCertificateCheck`, also not in a test,** because anybody on the way could then answer in place of the server.
2. **A call that sends a secret in another header than `Authorization`, or that changes something, has `-MaximumRedirection 0`.**
   PowerShell removes only `Authorization` before it follows a redirect, and it can turn a `POST` into a `GET` without its content and report success.
3. **No `Invoke-Expression`, and `[scriptblock]::Create` only with a text of our own,** because a value in the text can bring its own commands.
   A command with changing arguments is called with `&` and a list or a hashtable.
4. **A value in generated PowerShell code stands in single quotes and passes through `[System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent()`,** because escaping by hand misses the curly apostrophe, which ends a text too.
   A parameter is better where one is possible.
5. **A password, a key or a token comes from `Get-SecureRandom` or `[System.Security.Cryptography.RandomNumberGenerator]`, never from `Get-Random`,** whose next value can be computed.
   A text of random characters comes from `GetString()` of that class, because a command with `-Count` never repeats a character.
6. **A web call has `-ConnectionTimeoutSeconds` and `-OperationTimeoutSeconds`,** because a server that stops answering otherwise holds the script without an end.
7. **A started script that reads [text from outside](080-security.md#outside-input) limits every pattern to one second with its first statement,** because a text that is made for it can keep a pattern busy without an end:

   ```powershell
   [System.AppContext]::SetData('REGEX_DEFAULT_MATCH_TIMEOUT', [timespan]::FromSeconds(1))
   ```

   It stands first, because the runtime reads the value once, at the first use of its patterns, and never again.
   Two things use them earlier and switch the limit off without an error, so such a script has neither: a `[ValidatePattern()]` on a parameter of the script, whose value the body checks instead, and a static field such as `[regex]::InfiniteMatchTimeout` outside a function.

## Speed

1. **The clear form comes first.**
   A faster form that is harder to read needs a measurement, and a comment names what was slow.
   The exception is a [hashtable for a search inside a loop](#lists-and-objects).
2. **`Get-Content` is the normal way to read lines.**
   `[System.IO.File]::ReadLines` replaces it for a file that is long and read often, with a comment that says so.
3. **Work runs in parallel when it waits for something or takes long, and a measurement shows the gain.**
   The parts share nothing, or a type made for threads, because such a fault shows only now and then.
   The block sets strict mode and `Stop` itself, because neither reaches it from the script.
   The result of every job is fetched with `Receive-Job`, because a failed job says nothing by itself.
