---
title: C# language features
type: rules
summary: The C# language version, the language features the code uses and where, collection arguments, labelled jumps, closed hierarchies and unions, and the form of records and structs.
audience: [agent, human]
covers: [.editorconfig]
last_reviewed: 2026-12-26
status: current
---

# C# language features

These rules cover the language version and the features of the C# code of every project of the repository.
Layout, braces, patterns and logging are in the [C# coding rules](110-csharp-coding.md), and JSON, Native AOT and warnings in the [C# rules for JSON, Native AOT and analysers](120-csharp-json-aot-and-analysers.md).
A project on an engine with an older compiler uses the features that this compiler supports, and the page of the engine says which.
<!-- conventions-check: allow link-first-mention - The folder can be missing -->
An ID that starts with RUL belongs to the analysers in `src/CodeRules.Analyzers`, and where a project does not have them, the review checks these rules.

## Language version

1. **`LangVersion` is `latest`, set once for all projects, and never `preview`.**
   <!-- conventions-check: allow link-first-mention - The file can be missing -->
   The version then comes with the SDK that `global.json` pins.
   A preview version changes between releases of the SDK and breaks the build of whoever takes the code.
   The one exception is a short C# expression in a view of MAUI, which the page *MAUI rules* describes.
   Without the property each target framework has a language of its own, so one source for several of them could use only the oldest one, and a project for .NET Standard 2.0 falls back to C# 7.3 (tried on 2026-12-24).
2. **No `#if` for a framework that the project no longer targets,** because the build compiles every target framework and such a block is dead code.

## Language features

1. **File-scoped namespaces** (IDE0161), because one level of indentation less keeps lines short.
   The `using` directives sit outside the namespace (IDE0065) with `System` first.
2. **`ImplicitUsings` stays off,** so every file names what it uses.
   A `global using` that a whole project shares goes into a `GlobalUsings.cs` at the root of the project, never into a `<Using>` item, because a reader looks for it in a C# file and an editor may not read the item.
3. **A primary constructor where a type only stores its dependencies** (IDE0290).
   A constructor that validates its arguments does more than store and keeps its explicit form.
4. **A collection expression for every collection it compiles for** (IDE0300 to IDE0305), so there is one way to create a collection.
5. **`required` and `init` for a property that must be set at creation and then stays fixed,** because the compiler then rejects an incomplete object.
6. **Arithmetic is checked** (`CheckForOverflowUnderflow`), so an overflow throws instead of wrapping to a wrong number.
7. **An extension method sits in an `extension` block** (RUL0029), because the receiver is declared once and the callers stay the same.
   A `[LoggerMessage]` method stays a `this` method, because its generator reads only that form.
   No extension is for `object`, because it would appear on every value.
8. **A setter that validates its value uses the `field` keyword,** so an invalid value fails where it is assigned.

## C# 15 features

They need the SDK of .NET 11 or later.

1. **Pass a capacity or a comparer as a collection argument.**
   The comparer then stays visible next to the elements:

   ```csharp
   List<T> items = [with(capacity: count), .. source];
   HashSet<string> names = [with(StringComparer.OrdinalIgnoreCase), .. source];
   ConcurrentDictionary<string, int> counts = [with(StringComparer.Ordinal)];
   ```

   IDE0028 reports many cases of the old form and not all of them, so search for the rest.
   These cases keep `new(...)`:

   - a property or field of an interface type, such as `IReadOnlyDictionary<TKey, TValue>`, which takes no collection expression
   - an initialiser with `{ key, value }` pairs or index assignments
   - a copy of a dictionary, `new(source, comparer)`, because no dictionary type takes a spread (CS9215)

   For an argument or a return value of an interface type, create the collection in a local of the concrete type and pass that.
2. **Leave an outer loop with a labelled jump** (`break <label>;`, `continue <label>;`, IDE0410) instead of a flag variable or `goto`.
   A flag that only ends a loop is a second piece of state that the reader has to follow.
3. **Mark a hierarchy `closed` when code switches over it** and all its types live in one assembly.
   The switch then needs no discard arm, and the compiler reports a case that was forgotten.
   A `closed` class is implicitly abstract, so a base type that is created anywhere stays as it is.
   Never use it to change the shape of something serialised.
   `InferClosedTypePolymorphism` of `System.Text.Json` stays off for that reason, because it adds a `$type` to the JSON of a closed hierarchy.
4. **A `union` needs the owner's agreement, in every place.**
   It fits an internal result with a fixed set of cases that callers switch over.
   The reasons for the agreement:

   - The analysers misread unions: CA1508 calls the arms of a switch over one "always true" (measured on 2026-11-12).
   - In a public type or a JSON shape a new case breaks every consumer that is already compiled, and consumers update on their own schedule.

   A union that was agreed is `readonly` with `sealed record class` cases, and a union in a public or serialised shape names its classifier, its `required` properties and what an older reader does with a new case.
   A switch expression over a union has no discard arm, because the compiler reports a forgotten case (CS8509) only without one.
5. **An extension indexer only where an indexer is the natural form,** because an indexer on a type that does not own it hides a search behind plain syntax.

## Records and structs

1. **A record is a `sealed record class`.**
   The word `class` says what the type is, and `sealed` closes it to inheritance.
   The base of a hierarchy is the exception.
   Its properties are `init` properties in the body, `required` where a value must be given, and not positional parameters, because constructor binding breaks silently when a name drifts.
   A record whose values are validated together keeps a constructor and get-only properties.
   An entity of Entity Framework Core is [no record](290-csharp-web.md#contexts-and-entities).
2. **Every struct written by hand is a `readonly record struct` in body form, and so is every small immutable value.**
   The compiler writes the equality, so a new property cannot be left out of it.
   An existing record class of this kind is changed when the code around it changes, because two forms for the same thing otherwise stay side by side.
   A default value in its primary constructor, such as `int count = 10`, then moves into an explicit constructor or to the callers, because a struct cannot initialise a property without such a constructor (CS8983).
   A value that needs identity or inheritance, or holds a collection of other values, is a `sealed record class`.
   A class that raises change notifications stays a class.
   The public types of a library stay classes, because a struct cannot become a class later without breaking its callers.
3. **A struct keeps `[StructLayout(LayoutKind.Auto)]`,** because MA0008 asks for the layout to be stated.
4. **A readonly struct parameter takes `in`** (RCS1231), which avoids a copy at each call.
   It stays by value where the language or a tool rejects `in`: `async` methods, iterators, captured lambdas, `[LoggerMessage]` methods, `Nullable<T>`, the operators that the compiler writes for a record struct, and a handler or binding whose generator does not support it.
   `ref readonly` is only for a method that keeps the reference or returns it, because it warns every caller that passes a value without a place in memory (CS9193).
5. **A record with a secret declares a `PrintMembers` that leaves the secret out, or is a class,** because [the `ToString` that the compiler writes](https://learn.microsoft.com/en-us/dotnet/csharp/programming-guide/classes-and-structs/how-to-override-the-tostring-method) prints every public property, and one log line then shows a password:

   ```csharp
   private bool PrintMembers(StringBuilder builder)
   {
       builder.Append(nameof(Name)).Append(" = ").Append(Name);
       return true;
   }
   ```

   Where every property is a secret, it only returns `false`.
   CA1822, MA0038 and IDE0060 then get a suppression, because the compiler asks for exactly this signature.

6. **A record that holds a collection is not compared and is no key,** unless it declares `Equals` and `GetHashCode` that compare the elements.
   [A list or an array compares by reference](https://learn.microsoft.com/en-us/dotnet/csharp/fundamentals/expressions/equality), so two records with the same elements are unequal, and nothing reports it.
7. **A type carries no kind suffix** such as `Struct` or `Model`, because its folder and namespace already say where it belongs.
