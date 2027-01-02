---
title: The RUL analysers for C#
type: reference
summary: What each of the analysers RUL0001 to RUL0029 in src/CodeRules.Analyzers reports and skips, how a project gets them, and how one is switched off.
audience: [agent, human]
covers: [src/CodeRules.Analyzers/**, Shared.Build.targets]
last_reviewed: 2026-12-31
status: current
---

# The RUL analysers for C#

The analysers in [src/CodeRules.Analyzers/](../../src/CodeRules.Analyzers/) check rules that no package checks.
They belong to the [C# language features](100-csharp-language.md), the [C# coding rules](110-csharp-coding.md), [JSON, trimming and analysers](120-csharp-json-aot-and-analysers.md), [asynchronous C# code](250-csharp-async.md), [errors and resources](260-csharp-errors.md), [unsafe code](500-csharp-native-code.md) and [tests](270-csharp-tests.md).
This page says what each one reports and skips, and those pages give the reasons.

## How a project gets them

- [Shared.Build.targets](../../Shared.Build.targets) adds them to every project that imports it, test projects included.
- A project that must build without them sets the property `UseCodeRules` to `false`.
- They have the category `Style` and the severity warning, and the [.editorconfig](../../.editorconfig) makes RUL0007 an error.
- They skip generated code, that is the output of source generators and of the SDK and every file that the `.editorconfig` marks as generated.
- They run in the compiler of every SDK from 11.0.100 on.
- The solution has to list the project, because the checks build only what it lists.
- The project takes only [Shared.Build.props](../../Shared.Build.props) from the root folder.
  Its packages and versions stand in its own project file, and a central list of versions does not apply to it.

**No formatter such as [CSharpier](https://csharpier.com) runs beside the analysers** (decided on 2027-01-02 after a trial of version 1.4.3), because it has no switch for a single rule and works against three of them:

- It puts the opening parenthesis of a wrapped list at the end of a line, which RUL0006 reports.
- It removes the blank lines between the groups of `using` directives, which RCS0015 asks for.
- It adds no blank line after a wrapped statement, which RUL0009 asks for.

What it would bring is that it wraps long lines by itself.

## Braces, patterns and collections

| Rule | Reports | Skips |
|---|---|---|
| RUL0001 | A body without braces of a `for`, `foreach`, `while`, `do`, `using`, `lock` or `fixed`, every such branch of an `if` with an `else`, and a body over several lines of an `if` without one | A `using` or a `fixed` directly followed by another of its kind, whose braces belong to the last one |
| RUL0007 | The braces around the single-line body of an `if` without `else` when the condition fits on one line | A body that is a declaration or a labelled statement or that is or holds an `if`, and a block with a comment or a directive in it or next to its braces |
| RUL0002 | A comparison with constants that a [pattern can express](#comparisons-that-rul0002-reports) | An expression tree, which cannot hold a pattern, and a comparison that a pattern would change |
| RUL0003 | A public, protected or internal method, operator, property, indexer, field or record parameter whose type is a [mutable collection](#collections-that-rul0003-reports), also inside `Task<T>` and `ValueTask<T>` | A `private protected` member, a member of a type that is private or `private protected`, test projects, overrides and interface implementations, and the members that [keep their mutable type](#collections-that-rul0003-reports) |

### Comparisons that RUL0002 reports

- A chain on one variable, field or property: a lower and an upper bound (`x >= 0 && x <= 10`), `x == A || x == B`, `x != A && x != B` and `x < A || x > B`.
- A single relational comparison (`x < 0` becomes `x is < 0`) where the pattern means the same.

A pattern makes its comparisons at once, so the rule joins the comparisons of a chain only when no call and no write stands between them.
A `nameof` is no call here, because it runs nothing.
In `reader.Kind != A && reader.Read() && reader.Kind != B` a joined pattern would read the old value, and in `x != A && reader.Read() && x != B` it would decide anew whether the call runs.
This has two limits, because the rule cannot see what other code does:

- A chain with a harmless call in between is not reported, although a pattern would mean the same.
- A chain on a property whose getter changes something is reported, although a pattern reads it once instead of twice.

A chain that is never or always true, such as `x > 10 && x < 0`, is reported on purpose, because the compiler then refuses the pattern (CS8518) or warns about it (CS8794) and so names a fault that the code already has.

It skips a comparison that a user-defined operator makes, one with `NaN`, one with a constant that the type of the value does not take (a `float` with `0.1`) and one of references, such as an `object` with a text.
A single comparison is skipped as well in these cases:

- The value is nullable.
- The comparison converts the value and the constant has another type (`b < 5` for a `byte`, but not `l < 5` for a `long`).
- No value or every value passes it (`u < 0` or `u >= 0` for a `uint`), because the compiler rejects the first pattern and warns about the second.

### Collections that RUL0003 reports

- An array, except `byte[]`, which is binary data.
- `ICollection<T>`, `IList<T>`, `ISet<T>`, `IDictionary<TKey, TValue>` and the two without a type parameter, `IList` and `IDictionary`.
- A type that implements one of them, such as `List<T>`, `Dictionary<TKey, TValue>`, `ObservableCollection<T>`, `ConcurrentDictionary<TKey, TValue>` or the builder of an immutable collection.
- `Queue<T>` and `Stack<T>`.

The read-only types of `System.Collections.ObjectModel` and the types of `System.Collections.Immutable` and `System.Collections.Frozen` are not mutable.
A conversion operator is told to use one of these types, such as `ImmutableArray<T>`, because C# [allows no conversion to an interface](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/operators/user-defined-conversion-operators).
These members keep their mutable type:

- A property with a public setter of a type that a JSON context lists and that has no `[JsonConstructor]`, because the serialiser fills that type through its setters.
- An extension method that returns the type that it extends, such as a registration method that returns its `IServiceCollection`, so that calls can follow each other.
  An extension of an array or of a type from `System.Collections` is reported.
- The operators `++` and `--`, and a conversion to the type that declares it, because C# leaves them no other result.

## Types

RUL0005 reports a `public`, `protected` or `protected internal` method that returns a tuple, also a nullable one and one inside `Task<T>`, `ValueTask<T>` and `IAsyncEnumerable<T>`.
The word at the method counts and not the visibility of its type, so a `public` method of an `internal` class is reported.
It skips `internal`, `private protected` and `private` methods, those of a file-local type, test projects, overrides and interface implementations.

| Rule | Reports | Skips |
|---|---|---|
| RUL0028 | Every `#region`, also in test projects and in code that an `#if` leaves out | Nothing |
| RUL0029 | A method with a `this` parameter, also in test projects | A `[LoggerMessage]` method, whose generator reads only this form, and every language version before C# 14 |

When a constraint of the receiver names another type parameter, both stand on the block, such as `extension<TSelf, TValue>(TSelf self) where TSelf : IHas<TValue>`.

## Asynchronous methods

### RUL0010: An argument check in an async method

It reports an `async` method that checks an argument before its first `await`, also an asynchronous iterator, an override and an interface implementation, because the split into two methods changes no signature.

A check is one of these:

- A call of a throw helper with a parameter of the method or a value taken from one.
  A throw helper is a static method without a result that has a parameter `string paramName`, so those of the framework count and those that the project writes in the same form.
- A `throw` of a new `ArgumentException` or of a type derived from it.

It skips test projects, `async void`, the entry point of a program, local functions and lambdas, a check of the state of an object such as `ObjectDisposedException.ThrowIf`, and a check in a `try` block with a `catch`.

### RUL0011: The order of token and progress

It reports a method or a constructor with a parameter after its `CancellationToken` that is neither a token nor an `IProgress<T>`, and one with an `IProgress<T>` in front of the token.

- An optional parameter behind a required token is reported too, and the token then gets a default and moves behind it.
- It skips overrides and interface implementations, so the finding is at the declaration that dictates the order.
- It skips a token that an extension method extends.
- A `params` parameter, one by reference such as `out`, and one with an attribute such as `[CallerMemberName]` may follow the token.

### RUL0012: A returned task

It reports each task that a method, a local function or a lambda returns without `await`.
It skips the whole function in these cases:

- It checks an argument in the sense of [RUL0010](#rul0010-an-argument-check-in-an-async-method).
- It returns only tasks that are completed already, such as `Task.CompletedTask` or `Task.FromResult(value)`.
- It returns `null`, `default` or something else somewhere that cannot be awaited.
- It returns from a `try`, `using` or `lock`, or after a `using` declaration in the same block.
- It cannot be `async`: it has a parameter by reference or of a `ref struct`, it is unsafe or synchronised, or it is part of an expression tree.

### Tasks and async void

| Rule | Reports | Skips |
|---|---|---|
| RUL0018 | A task that is assigned to a discard (`_ = SaveAsync();`), which silences MA0134 | A discarded result of an `await` and a discard of anything else |
| RUL0019 | A `TaskCompletionSource` that is created without `RunContinuationsAsynchronously` | Options that are no constant, because only the caller knows them |
| RUL0020 | An `async void` method or local function whose name ends with `Async`, about which RCS1047 is silent | An override and an implementation of an interface |

## The runtime and trimming

| Rule | Reports | Skips |
|---|---|---|
| RUL0021 | A `#pragma warning disable` or a `SuppressMessage` for a trim or AOT warning (`IL2xxx`, `IL3xxx`) | `UnconditionalSuppressMessage`, which the publish sees, and a `#pragma` without an ID |
| RUL0022 | A `stackalloc` of more than 1024 bytes, and one whose length nothing compares with a constant first | The size of a structure, which counts as one byte for each element |

RUL0022 accepts a comparison with a constant above zero, a throw helper such as `ThrowIfGreaterThan`, and `Min` or `Clamp` with a constant, all of them before the `stackalloc` in the same member.
`Min` or `Clamp` with a constant counts wherever it stands in the length, so `Math.Min(length, 256) + 1` has a limit.
An element such as `sizes[index]` is a number of its own: the comparison of the element counts, and that of its index does not.
Any other call is judged by the numbers that it takes, because the rule cannot see what the call does: `Math.Max(length, 16)` has a limit when `length` has one, and the review looks at a call that makes its number larger.
A call without such a number, such as `GetLength()`, has none: put its result into a variable and compare that, because the next call can give another result.
The condition of a conditional expression needs no limit, and neither do the input and a `when` clause of a `switch` expression, because they only choose a value: `Math.Min(length, 256) + (other > 3 ? 1 : 0)` has a limit.
The values need one, and a choice between constants alone, such as `length > 3 ? 2 : 1`, has it by itself.
It checks neither the direction of the comparison nor the height of the limit, so the review looks at both.

## Errors and resources

| Rule | Reports | Skips |
|---|---|---|
| RUL0013 | The filter of a `catch` of `Exception` or `SystemException` that only leaves types out, in every form of `is not` and `!(... is ...)` | A `catch` that throws, because the failure goes on, and a filter with any other condition, such as a token that was cancelled |
| RUL0014 | `TaskCanceledException` in a `catch` or in its filter | Every other place, such as a test that expects the type |
| RUL0015 | `Dispose(bool)` and `GC.SuppressFinalize(this)` in a sealed class | An override, an implementation of an interface, a struct, the call in a class that has or inherits a finalizer, and the call for another object |
| RUL0016 | An exception type that adds a property and does not override `ToString()` itself, also when its base type does | A property that is private, static, an override or an explicit implementation of an interface |
| RUL0017 | The message of a new exception, or of a call of its base constructor, that stands in the code as text and does not end with `.`, `!` or `?`, also one that ends with a value | Test projects, an empty message, one from a constant or a variable, and one that ends with the `Message` of something else, which has its own full stop |

RUL0016 does not see whether `ToString()` returns every property, so the review looks for that.

## Wording and parameters

| Rule | Reports | Skips |
|---|---|---|
| RUL0023 | A `//` comment behind code, every `/* */` comment, and a comment that begins with a lower-case letter or does not end with `.`, `!`, `?` or `:`, also in test projects | [These comments](#comments-that-rul0023-skips-or-allows) |
| RUL0024 | An ordinary or interpolated string, also a UTF-8 one, with `\"` or `\\`, and a verbatim string with a backslash, a quote or a line break | A string on one line that starts or ends with a quote, a string with the escape of a control character, such as `\n` or `\u`, a verbatim string that needs no `@`, a character literal, and every language version before C# 11 |
| RUL0025 | A method or a constructor that other types see and that has two or more `bool` or `bool?` parameters passed by value | Test projects, overrides and interface implementations, operators, `extern` and `[LibraryImport]` methods, lambdas, local functions, delegate types, and a constructor in which every such parameter has a property of the same name, in any case |

### Comments that RUL0023 skips or allows

`//` lines that each stand alone on their line, with nothing between them, are one comment.
A comment behind code and a `/* */` comment get only the finding of their place.
A closing bracket or quote may follow the mark at the end.

It skips these comments:

- A documentation comment, a comment in a directive line, such as the reason of a `#pragma`, and code that a directive leaves out.
- A comment without a letter, such as a line that separates.
- A comment that a tool reads: one that begins with `language=`, `lang=`, `ReSharper`, `cspell:`, `@formatter:`, `csharpier-ignore` or `spell-checker:`, and one that holds `NOSONAR`.
  Such a line is not joined to the lines around it.
- Commented-out code, that is a comment that ends with `;`, `{` or `}`, because S125 reports it.

The end is not checked when the comment ends with an `http://` or `https://` address, because a full stop would become a part of it.

A lower-case start is allowed when the first word is an identifier:

- It has an upper-case letter, a digit, an underscore, a dot, a bracket or a backtick.
  A dot or another mark behind the word does not count.
- Or the same word is an identifier in the file.
  A keyword such as `if` or `return` is no identifier.

## Tests

| Rule | Reports | Skips |
|---|---|---|
| RUL0026 | A test class of xunit that sets the current directory, an environment variable or a default culture of all threads | A class in a collection with `DisableParallelization`, an assembly that runs no tests in parallel, and a class without a test, such as a fixture, for which the review looks |
| RUL0027 | An `if`, a `switch` and a loop in a test method of xunit or NUnit, `[UnityTest]` included, also in a lambda inside it, and of nested ones only the outermost | Every helper outside a test method, a switch expression and `?:` |

## Expressions and blocks

### RUL0006: The parentheses of a list over several lines

It reports a list of arguments, attribute arguments or parameters that has an item on another line than its `(`, when the `(` shares its line with the name or the first item, or the `)` with the last item.
It skips a list whose items all start on the line of the `(`, the parameter list of a lambda, a bracketed list and an empty list.
It checks neither the column nor what follows the `)`.

### RUL0004: An object with an initialiser inside a call

It reports an object with an initialiser that is passed without a named local, and one that is an element of a collection initialiser or a collection expression.
It skips an expression tree and the places outside a statement: a constructor initialiser (`: base(...)`, `: this(...)`), the base arguments of a primary constructor, and the initialiser of a field, an event or a property.
An object that is assigned, returned or nested in another initialiser is not reported, and neither is one that reaches a call through a conditional expression, `??`, a switch expression, a tuple or an array initialiser.

Three kinds of places are reported although a local before the statement would change what the code does or would not compile.
Split the statement there, so that the local stands where the object is created:

| The object is created | A local before the statement | Reported | Write instead |
|---|---|---|---|
| Only sometimes: behind `?.`, `&&`, `\|\|`, `??`, `?:` or in a switch arm | Creates it always | `list?.Add(new Item { Id = Next() });` | `if (list is not null) { Item item = new() { Id = Next() }; list.Add(item); }` |
| In every round: in the condition of a loop | Creates it once | `while (Take(new Item { Id = Next() })) { }` | `while (true) { Item item = new() { Id = Next() }; if (!Take(item)) break; }` |
| From a value that exists only inside the statement: a pattern variable, a `case` guard, a `catch` filter or a query | Does not compile, because the value does not exist yet | `if (value is int id && Take(new Item { Id = id })) Run();` | `if (value is int id) { Item item = new() { Id = id }; if (Take(item)) Run(); }` |

In a query, a `let` clause holds the object, and for a guard or a filter a method of its own creates it.
When an earlier argument of the same call calls something as well, bind that one to a local first, so that both run in the old order.

### RUL0008: The lines of a conditional expression

It asks for one line when the whole line has at most 120 characters, and for three lines otherwise.

- The line counts with its indentation and with what stands before and after the conditional.
- A nested conditional and the one around it never fit, so each shows its levels.
- Over three lines, the `?` and the `:` are each the first token on their line, and each is checked on its own.
- A conditional that cannot be joined keeps its lines: one with a comment, a directive or a part over several lines.
- An expression-bodied member, a lambda, an argument and a conditional `ref` expression follow the same form.

It checks neither the indentation nor what follows the tokens.

### RUL0009: The blank line after a wrapped statement

It reports a statement over several lines that no blank line follows, when its end is open or when it holds a conditional expression over three lines.

- The end is open when the last line begins with an operator, with the `.` or `?.` of a call chain, or with an argument or value of its own.
- It is open too when a raw string or another string over several lines ends on the last line, also as the last argument (`""");`) or with a call behind it.
  A bracket that closes a value inside an interpolated string belongs to the string.
- A last line that begins with `)`, `]` or `}`, or that holds only the semicolon, closes the statement.
  Such a statement is reported only for a wrapped conditional.
- It covers an expression statement, a local declaration, `return`, `throw` and `yield return`, and a conditional in the block of a lambda belongs to the statement inside the lambda.
- The last statement of a block, a switch section or a file with top-level statements needs no blank line.
- An expression-bodied member and the initialiser of a field or a property are no statements, because RCS0010 already asks for a blank line between members over several lines.
- A conditional in the header of a compound statement, such as the condition of an `if`, is not checked.
