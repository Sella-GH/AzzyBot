---
title: C# coding rules
type: rules
summary: Types and names, one type per file, braces, patterns, collections, expressions, texts, events, comments, constants, points in time, files, argument validation, logging and tests.
audience: [agent, human]
covers: [.editorconfig]
last_reviewed: 2026-12-26
status: current
---

# C# coding rules

These rules apply to the C# code of every project of the repository.
The language version and its features are in [C# language features](100-csharp-language.md), and JSON, Native AOT and the analysers in the [C# rules for JSON, Native AOT and analysers](120-csharp-json-aot-and-analysers.md).
Folders and XML documentation differ between a published library and an app, and each kind that the repository holds has a page of its own.
A rule that the build enforces is named with its diagnostic ID, and its severity comes from the analysis level, the build files or the [.editorconfig](../../.editorconfig).
<!-- conventions-check: allow link-first-mention - The folder can be missing -->
An ID that starts with RUL belongs to the analysers in `src/CodeRules.Analyzers`, and where a project does not have them, the review checks these rules.
A repository with these analysers also has the page *The RUL analysers for C#*, which says what each one skips.

## Types and names

1. **One type per file, and no type nested in another, a private one included.**
   A reader finds a type by the name of its file (MA0048).
   The generic twin of a type sits in `<Name>.T.cs`.
   A partial file that a generator needs is named by the generator.
   A second job goes into a type of its own, never into a partial file, because that keeps one type with all its dependencies.
2. **Write the type explicitly, never `var`** (IDE0008), so it is visible without an editor.
3. **Use the keyword types** (`string`, `int`), never `String` or `Int32` (IDE0049), so there is one spelling.
4. **The case of a name says what it is** (IDE1006), so a reader sees it at the place of use:

   | Name | Form |
   |---|---|
   | Namespace, type, member, local function, constant (a local one too) and static field | `PascalCase` |
   | Private and internal field of an instance | `_camelCase` |
   | Parameter and local variable | `camelCase` |
   | Type parameter | `T`, or `T` and a word in `PascalCase` |
5. **Four spaces, CRLF, UTF-8, a final newline and no trailing white space,** as the `.editorconfig` sets, because a mixed file shows up as a change of every line.
6. **A `public`, `protected` or `protected internal` method returns a named type, never a tuple** (RUL0005).
   A tuple carries no documentation, cannot gain a member without breaking its callers, and a JSON serialiser writes it without its elements.
   The word at the method counts, also in an internal type, because the method then stays right when the type becomes public.
   An `internal`, `private protected` or `private` method and one of a file-local type may return a tuple, because its callers are in the same project and change with it.
   Overrides, interface implementations and test projects are exempt.
7. **A name is made of whole words that say what the thing is, and a Boolean is affirmative** (`HasLegalNotice`, never `NoLegals`), because an abbreviation has to be guessed and a negated name is read twice in a condition.
   A single letter is only for the counter of a loop, `e` in an event handler and the parameter of a lambda on one line.
8. **A name that this project chooses is British, and one that implements, overrides or mirrors a member of a framework keeps the spelling of the framework,** because one variety lets a search find every place.
9. **A compound word and an acronym have the capitals of [Microsoft's table](https://learn.microsoft.com/en-us/dotnet/standard/design-guidelines/capitalization-conventions)** (`WhiteSpace`, `UserName`, `Endpoint`, `Id`, `IOStream`, `HtmlTag`), because `IsWhitespace` beside the `IsWhiteSpace` of the framework is a second name for one thing.
   A name from a native library keeps its form.
10. **Constants and fields stand before the constructors and methods of a type,** because a reader needs the state of an object before its behaviour.
11. **A method that other types see has at most one `bool` parameter** (RUL0025).
    `Update(station, true, false)` does not say what the values mean, and two swapped values compile.
    Two or more become enums or a record with named properties.
    A constructor that only fills properties of the same names is free.
12. **Compare two values of a type parameter with `EqualityComparer<T>.Default`,** or with `ReferenceEquals` where identity is meant, because [`==` compares only references there](https://learn.microsoft.com/en-us/dotnet/csharp/programming-guide/generics/constraints-on-type-parameters).
13. **A method whose complexity is above 25 is split,** because every branch is a path that a reader follows and a test covers (CA1502).
    Where it reads better in one piece, such as a flat `switch`, a suppression says so.
    CA1501, CA1505 and CA1506 report a deep inheritance, a method that is hard to maintain and one that uses many types in the same way.
14. **The code names a type by its short name, with a `using` directive at the top of the file,** because the directives then show what the file depends on and a line stays short.
    The full name stands only where the short one means something else, such as `System.IO.Path` in a class with a property `Path`.
    A `cref` follows [a rule of its own](#xml-documentation).
15. **A type gets a name that neither the framework nor this repository uses already,** such as `GameWindow` instead of `Window`, because every file that uses both otherwise needs full names or an alias.
    A more specific noun solves it.
16. **Every declaration has its accessibility modifier, also a member of an interface** (`public`, IDE0040), because a reader then sees who can use it without knowing the default of each kind of declaration.
    It is missing only where the language allows none, such as at an explicit interface implementation, a static constructor or a local function, and at a partial method that a generator declares without one.
17. **What CA1716 reports gets another name, and the rule is never switched off or suppressed,** in a test project neither.
    It reports a visible namespace or type, or a virtual or interface member, that is named with a reserved word of a .NET language, such as `Shared` or `Stop` in Visual Basic, because a program in that language can use it only with extra marks around the name.
18. **No `#region`** (RUL0028), because an editor folds it and the reader does not see the code in it.
    A type that needs regions to be read has more than [one job](070-code-layout.md#one-job-per-file), so split it.

## Braces, patterns and collections

1. **Every body has braces, with one exception: an `if` without `else` whose body is one statement on one line** (RUL0001, RUL0007).
   The exception keeps short guards short.
   So both branches of an `if` with an `else` have braces (RCS1126), and so do `for`, `foreach`, `while`, `do`, `using`, `lock` and `fixed`, also around a single statement.
   A `using` directly followed by another `using` counts as one block with the braces of the last one (RCS1005), and so does a `fixed` followed by another `fixed`.
2. **Compare with `null` by pattern** (`is null`, `is not null`, RCS1248), because `==` can be overloaded and a pattern cannot.
3. **Prefer a constant or relational pattern to a comparison** (`is 0`, `is < 0`, `is >= 0 and <= 10`, RUL0002), because the pattern names the value once and reads the same everywhere.
   MA0148 and MA0149 report `==` and `!=` with a constant.
   A comparison that an overloaded operator or a nullable value makes, a `NaN` and an expression tree stay as they are, because a pattern means something else there or does not compile.
4. **Create a collection as the [language features](100-csharp-language.md#language-features) say.**
5. **A dictionary or a set of strings names its comparer** (MA0002), because the default hides the choice between ordinal and culture.
6. **Return and expose a collection as a read-only interface** (`IReadOnlyList<T>`, `IReadOnlyDictionary<TKey, TValue>`, RUL0003), because a caller must not change what it was given.
   The concrete type stays where the caller has to change the collection, where a serialiser fills it through a setter, or where an analyser asks for it on a private member (CA1859).

   A view model whose collection changes while the interface shows it keeps the `ObservableCollection<T>` private and exposes a `ReadOnlyObservableCollection<T>`.
   The wrapper passes on every change, so a binding sees it, and only the view model can add or remove an item:

   ```csharp
   private readonly ObservableCollection<Item> _items = [];

   public ReadOnlyObservableCollection<Item> Items
       => field ??= new(_items);
   ```

7. **A parameter has the least specific collection type that the method needs,** `IEnumerable<T>` to go through it once, `IReadOnlyList<T>` to count or to index, and a list only to fill it, because a caller with another collection otherwise has to copy it first.
8. **A collection is empty and not null where empty says the same,** so no caller checks for null before a loop.
   Where null means something else, such as a value that a service left out, the documentation of the member says what.

## Expressions and blocks

1. **Put the parentheses of a parameter or argument list over several lines on their own lines,** aligned with the member, so the list reads as a block (RUL0006).
2. **Bind a repeated expression to a local** instead of computing it again, so that the two copies cannot drift.
3. **Bind an object with an initialiser to a named local before you pass it,** never `Add(new Item { Id = 1 })`, because an initialiser inside a call hides the call (RUL0004).
   Where RCS1124 asks to inline such a local, the local stays and the line carries a suppression with its reason and date.
4. **Scope a disposable with a `using` block when it must be released before the code that follows,** and hoist the declarations that it produces.
   The declaration form (`using var` without a block, written with its type) stays where holding the object to the end of the method is correct.
5. **A wrapped binary expression puts the operator at the start of the next line** (RCS0027), so the reader sees at the left edge how the parts belong together:

   ```csharp
   bool isReady = isConnected
       && isSignedIn;
   ```

6. **A conditional expression stands on one line when it fits** (RUL0008).
   A wrapped one has three lines: the condition in parentheses, then `?` and `:`, each first on its line and one indent deeper (RCS1051, RCS0028).
   The three parts then read as a block:

   ```csharp
   string label = (isRequired && !hasDefaultValue)
       ? "required, because nothing else in the configuration sets it"
       : "optional";
   ```

   It fits when the whole line, indentation included, has at most 120 characters, because a diff and two editors side by side still show such a line without scrolling.
   A nested conditional never fits.
   One inside an interpolation or a larger expression that would wrap moves into a local first.
7. **A blank line follows a wrapped statement whose end nothing marks,** unless it is the last one of its block, because the next statement would otherwise read as one more line of it (RUL0009).
   That is a statement whose last line begins with an operator such as `??`, with the dot of a call chain, or with an argument or value of its own, one that ends with a string over several lines, and every statement that holds a wrapped conditional expression.
   One whose last line begins with a closing bracket needs none, because that line marks the end.
8. **Join the parts of a path with `Path.Join`, never `Path.Combine`,** because `Path.Combine` drops every part before one that is rooted, so a name from outside can point outside the folder.
   Where a rooted path is meant to win, say so with `Path.GetFullPath(<path>, <base path>)`.
9. **A `switch` over an enum names every member,** also beside a `default` or a discard arm (IDE0010, IDE0072), so a new member shows every place that has to decide about it.
   Members that need nothing share one section with `default`.
   A `switch` statement over anything else has a `default` too, also one that only breaks.
10. **Use `Func` or `Action` instead of a delegate type of our own,** unless none of them can express the signature, because every reader knows them.
11. **The parameters of an event handler are `sender` and `e`, or discards,** as in the framework.
12. **A handler that nobody removes is a lambda, and one that has to be removed is a method,** because `-=` cannot remove a lambda.
    A subscriber that ends before its publisher removes its handler when it ends, because [the publisher otherwise keeps it alive](https://learn.microsoft.com/en-us/dotnet/csharp/programming-guide/events/how-to-subscribe-to-and-unsubscribe-from-events).
    A handler that an interface file names is a method too.
13. **A relative path has a base that the code names,** with `Path.GetFullPath(<path>, <base path>)`, because [the current directory](https://learn.microsoft.com/en-us/dotnet/standard/io/file-path-formats) belongs to the whole process and whoever starts the program chooses it.
    A path that somebody typed on the command line is relative to the current directory, and the code says so there.
14. **A calculation uses the method of the number type and not `Math` or `MathF`,** such as `int.Max` or `double.Round`, because [new methods](https://learn.microsoft.com/en-us/dotnet/standard/numerics) appear only on the types.
    The banned-symbol list holds both classes, and `Math.IEEERemainder` is `double.Ieee754Remainder`.

## Texts

1. **A text with a value in it is interpolated,** never joined with `+` and never built with `string.Format`, because the value then stands where it appears.
   Strings with no fixed text between them are the exception: `path + Extension` is joined with `+` (RCS1217), because an interpolation would add only its signs.
   Constants with fixed text between them are one interpolated constant.
   `string.Format` stays for a format that is read at run time, such as a translated text, because interpolation exists only for a text in the code.
2. **A raw string literal (`"""`) replaces `\"`, `\\` and `@"..."`** (RUL0024), because it looks like its result.
   A text on one line that starts or ends with a quote keeps its escapes, because the quotes of a raw literal and its own run together: `""""text""""` compiles and means the text without quotes.
   A text with a control character (`\n`, `\r`, `\t`, `\0`, `\u`) stays an ordinary literal, because a raw one takes the line ends of its file.
3. **An identifier is compared with `Ordinal`,** and with `OrdinalIgnoreCase` only where the system that owns the name ignores case.
   `CurrentCulture` is for a text that a person reads or sorts, and `InvariantCulture` is never used, because [it follows the rules of a language](https://learn.microsoft.com/en-us/dotnet/standard/base-types/best-practices-strings) and matches or sorts an identifier differently from what the code expects.
4. **A cut through a text from outside does not split a surrogate pair,** because half of one is no character, and the receiver shows a replacement sign or refuses the text.
   `char.IsHighSurrogate` on the last character that stays tells it.
   A text that a person reads is cut [between text elements](https://learn.microsoft.com/en-us/dotnet/standard/base-types/character-encoding-introduction) where that is visible.

## Comments

These rules are for `//` comments, on top of what [a comment says](050-writing-style.md#comments).

1. **A comment is a `//` line of its own above what it explains, never behind code and never `/* */`** (RUL0023), because a line has no maximum length and the comment would run out of sight.
   The reason of a `#pragma` stays in its line, because it belongs to the directive.
2. **It begins with a capital and ends with a full stop** (RUL0023), so the reader sees that it is complete.
   One that begins with an identifier keeps the spelling of the identifier.

## Constants

1. **A value that more than one type needs is one constant and never a repeated literal,** because one of two literals is forgotten at the next change.
   Two values that are equal and mean different things stay two constants, because they change at different times.
2. **A constant is a `const` in `PascalCase` and private only when nothing else could reasonably need it,** so that nobody depends on a value that was meant for one place and nobody repeats one that others need.
   Where shared constants live is in the page for the kind of project.

## Points in time

1. **A point in time is a `DateTimeOffset`, never a `DateTime`,** because it carries its offset and means the same moment on every machine.
   Where a framework returns a `DateTime`, convert it in the same expression.
2. **The current time comes from a `TimeProvider`,** never from `DateTime.UtcNow`, `DateTimeOffset.Now` and their siblings, because a test can replace the clock of a `TimeProvider`.
3. **A stored point in time is written with the format `"o"` and the invariant culture, and read with `ParseExact` and `RoundtripKind`,** because [the general format](https://learn.microsoft.com/en-us/dotnet/core/extensions/globalization) drops the offset and the fraction of a second.
   A format that another system fixes is a constant with a name.
4. **A date without a time is a `DateOnly` and a time of day is a `TimeOnly`,** because a time zone cannot move them to another day.

The banned-symbol list reports the first two outside the tests, and the review looks for them there.

## Files

**Save a file through a temporary one and a rename,** because a crash or a full disk in the middle of a write otherwise leaves half a file where a whole one was.

1. Write the new content to a temporary file in the same folder, because only a rename within one volume is a single step.
2. Flush it to the disk with `Flush(flushToDisk: true)`, because the rename can otherwise reach the disk before the content.
3. Replace the old file with `File.Move(<temporary>, <file>, overwrite: true)`, or with `File.Replace` where the framework has no such overload.
4. Delete the temporary file when a step fails or is cancelled, because nobody else removes it.

A file that the program can make again, such as a cache or a log, needs none of this.

## Argument validation

1. **Validate an argument with the throw helpers of the framework,** such as `ArgumentNullException.ThrowIfNull` and `ArgumentOutOfRangeException.ThrowIfLessThan`.
   A helper is one line, names the parameter itself and throws the same exception as a check written by hand.
2. **Do not write `x ?? throw new ArgumentNullException(nameof(x))`,** because it is a second form for the same check.
3. **A bad argument is an `ArgumentException` or one of its subclasses, and `InvalidOperationException` is only for the state of an object,** so a `catch` for expected failures never swallows a programming error.

## Unsafe code and native functions

Unsafe code, borrowed memory and the declaration of a native function are on a page of their own, [Unsafe code and native functions in C#](500-csharp-native-code.md).

## Errors and resources

What a `catch` names, how a failure is reported and how an object is released are on a page of their own, [Errors and resources in C#](260-csharp-errors.md).

## Security

The types and calls that keep the security rules are on a page of their own, [Security in C#](460-csharp-security.md).

## Services, settings and HTTP clients

The container, the lifetime of a service, options, the end of a host and the retries of a request are on a page of their own, [Services, settings and HTTP clients in C#](280-csharp-services.md).

## Web services and databases

Endpoints, answers and the use of Entity Framework Core are on a page of their own, [Web services and Entity Framework Core](290-csharp-web.md).

## Asynchronous methods

Signatures, waiting, argument checks, locks and parallel work have a page of their own, [Asynchronous C# code](250-csharp-async.md).

## Logging

1. **Log only through `[LoggerMessage]` partial methods,** never `LogInformation` or another direct call (CA1848).
   The generated code does no work when the level is off, and the message and its event ID stay in one place.
2. **The file of the log methods is ordered by level, from quiet to loud, and within a level by the class that logs.**
   A new entry goes into its place and never at the end, and an event ID stays with its method and is never used again.
3. **A placeholder in a message is `PascalCase`,** because log stores use it as the name of the field.
4. **The level says how bad the event is for the program,** because it decides what is written in production and what somebody is alerted about.

   | Level | For |
   |---|---|
   | `Trace`, `Debug` | Finding a fault |
   | `Information` | The normal course of the program |
   | `Warning` | Something unexpected that the program handles, such as an attempt that it repeats |
   | `Error` | An operation that failed, while the program goes on |
   | `Critical` | A failure after which the program cannot go on |

5. **What a message may hold** is in the [security rules](080-security.md#logs-and-messages), and which category it has in the [rules for services](280-csharp-services.md#the-category-of-a-log).

## XML documentation

How much is documented is in the page for libraries or for apps.
These rules hold in both.

1. **Refer to a symbol with `<see cref="..."/>`** and use `<c>` only for plain inline code, because the compiler checks a `cref`.
2. **Add no `using` directive only to shorten a `cref`.**
   Qualify the name instead, so the directives show what the code uses.
3. **Name a parameter with `<paramref>`, a type parameter with `<typeparamref>` and a keyword with `<see langword="..."/>`,** never with `<c>`, because the compiler checks the first two against the signature.
4. **The text of every tag is a whole sentence or phrase with a full stop,** as [Microsoft writes it](https://learn.microsoft.com/en-us/dotnet/csharp/language-reference/xmldoc/recommended-tags).

## Tests

Where tests stand, what they are named and what a test method holds are on a page of their own, [Tests in C#](270-csharp-tests.md).
