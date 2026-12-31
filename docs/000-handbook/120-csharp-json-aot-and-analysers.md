---
title: C# rules for JSON, Native AOT and analysers
type: rules
summary: Source-generated JSON, Native AOT and trimming, invariant formatting, analysers and warnings, suppressions, banned symbols, reproducible builds, targets of our own and Runtime Async.
audience: [agent, human]
covers: [.editorconfig]
last_reviewed: 2026-12-25
status: current
---

# C# rules for JSON, Native AOT and analysers

These rules apply to the C# code of every project of the repository and continue the [C# coding rules](110-csharp-coding.md).
A rule that the build enforces is named with its diagnostic ID, and its severity comes from the analysis level, the build files or the [.editorconfig](../../.editorconfig).

## JSON and serialisation

1. **JSON is source-generated.**
   Every serialised type is registered in a `JsonSerializerContext` of the project, because reflection-based JSON fails in a trimmed or AOT-compiled application.
   Every executable turns it off (`JsonSerializerIsReflectionEnabledByDefault` is `False`), so a type that nobody registered fails at its first use in a test and not only in the published application.
   The one exception is a package that has no support for source generation, for its own types only.
   An executable that needs such a package keeps reflection on with the reason beside the property, and its own types stay source-generated.
2. **Every call passes a `JsonTypeInfo<T>` property of the context,** never `GetTypeInfo(typeof(T))`, so a missing registration fails the build and not the call.
   An open generic type cannot have such a property, so `GetTypeInfo<T>()` of the options is the way there.
3. **Look for a converter of the framework before writing one,** and put a converter of our own on the property that needs it, where the generator and the trimmer see it.
4. **A `null` or a missing value that the type does not allow fails the read,** because [the serialiser otherwise accepts both](https://learn.microsoft.com/en-us/dotnet/standard/serialization/system-text-json/nullable-annotations), and the null checks of the compiler are then wrong.
   The shared build files switch that on for every context of an executable.
   A library cannot rely on them, because the setting belongs to the program that loads it, so each of its contexts sets `RespectNullableAnnotations` and `RespectRequiredConstructorParameters` to `true`.
   A context that sets one to `false` says why beside it.
   The switches of an executable also bind every package in its process that reads JSON, and a package whose types do not fit the answers that it gets then fails.
   Such an executable removes the two switches with the reason beside them, and sets both properties in each of its contexts and in every `JsonSerializerOptions` that it configures itself, such as those of ASP.NET Core, which do not take them from the context.
   Neither covers the elements of a collection, so code checks those.
5. **`UnsafeRelaxedJsonEscaping` is only for output that no HTML page takes,** such as a report in a file, because [it leaves characters unescaped](https://learn.microsoft.com/en-us/dotnet/standard/serialization/system-text-json/character-encoding) that are dangerous there.
   The banned-symbol list holds it, and the suppression names the output.

## Native AOT and trimming

The rules on reflection, LINQ, trim warnings and publishing bind every project that is published with Native AOT or is used by one.
The others bind every project.

1. **Add no reflection,** because it hides members from the trimmer and fails in the published application.
   Use patterns, generics, `nameof` or a switch expression instead.
   Where reflection cannot be removed, these come in this order:

   - The code states what it reads with `DynamicallyAccessedMembers` and [the narrowest member types](https://learn.microsoft.com/en-us/dotnet/core/deploying/trimming/fixing-warnings), never `All`, because every call is then checked.
   - The member carries `RequiresUnreferencedCode` or `RequiresDynamicCode` with a message that names another way.
   - The warning is [suppressed](#analysers-and-warnings), and `DynamicDependency` stands only beside such a suppression, because nobody checks either.
2. **Use no LINQ,** but loops and collections with a known size, because its generic code grows the binary and allocates on each call.
   The banned-symbol list for Native AOT holds it.
   Tests may use it.
3. **Trimming and AOT warnings are errors** (IL2xxx, IL3xxx), so the plain build fails and not only the publish.
   The Native AOT compiler takes over the list of errors, so a warning inside a package stops the publish too.
   When the program never runs that code, a target lets this one code stay a warning for the compiler alone, and its comment names the package, the place and the date.
   As a property of the project the setting would also let such a warning in our own code pass:

   ```xml
   <Target Name="KeepPackageTrimWarning" BeforeTargets="ComputeIlcCompileInputs">
     <PropertyGroup>
       <WarningsNotAsErrors>$(WarningsNotAsErrors);IL2070</WarningsNotAsErrors>
     </PropertyGroup>
   </Target>
   ```

4. **`PublishAot`, `PublishTrimmed` and `PublishSingleFile` are set in a project or props file, never only on the command line of a publish,** because [the build otherwise analyses nothing](https://learn.microsoft.com/en-us/dotnet/core/deploying/native-aot/) and runs with features that the published program lacks.
5. **A library that such an application references sets `IsAotCompatible`,** because its warnings otherwise appear only in the publish of the application, and the list of banned symbols for Native AOT does not apply to it.
6. **A new package, a new package version and a change of the serialisation come with a publish that shows no new warning,** because some warnings appear only there.
   Before you plan around a new API, read in the XML documentation of the package (`~/.nuget/packages/<id>/<version>/lib/<tfm>/*.xml`) what it does, and check that it is marked safe for trimming and AOT.
7. **A regular expression is a `[GeneratedRegex]` partial member with a timeout** (MA0110, MA0009).
   Only a pattern that is built at run time cannot be generated, and it has a timeout too.
   The generated code needs no start-up work, and a pattern without a timeout can hang on hostile input.
   MA0009 reports only a pattern that it cannot prove to run in linear time, so the review looks for the timeout of the others.
8. **Format invariant data with the invariant culture:** `string.Create(CultureInfo.InvariantCulture, $"...")` when the text holds a number, a date or a time.
   Invariant data is what a program reads again, such as a stored value, an address, a hash or a file name, and its text otherwise changes with the culture of the machine.
   A text that a user reads follows the region of the user, `CultureInfo.CurrentCulture`, and not the language of the interface.
   A text of only strings, characters, enum values or `Guid`s stays a plain interpolation (MA0185).
   Never set `CultureInfo.CurrentCulture` for it, because that changes every other text too.

## Analysers and warnings

<!-- conventions-check: allow link-first-mention - The folder can be missing -->
1. **The analysers run in every build,** with `AnalysisLevel` `latest-all` and `EnforceCodeStyleInBuild`: the analysers of the .NET SDK, Roslynator, Meziantou, Sonar, the banned-symbol analyser and, where the project has them, those in `src/CodeRules.Analyzers`.
   A rule that only the editor reports is seen by one person.
2. **A build ends with 0 warnings, in every configuration,** because a new warning is invisible among old ones.
   The checks build with warnings as errors, and a build of your own only shows them, so unfinished work still compiles.
3. **A finding is fixed.**
   It is suppressed only when the code is right and the rule is wrong there, as narrowly as possible, and [the suppression carries its reason and its date](050-writing-style.md#comments):

   ```csharp
   [SuppressMessage("Globalization", "CA1308:Normalize strings to uppercase", Justification = "The service expects lower case (2026-12-23).")]
   ```

   Never leave `<Pending>`, which is no reason.
   A trim or AOT warning (`IL2xxx`, `IL3xxx`) takes `UnconditionalSuppressMessage` instead (RUL0021), on the smallest member or local function, because the trimmer reads the compiled file, where [neither a `SuppressMessage` nor a `#pragma` remains](https://learn.microsoft.com/en-us/dotnet/core/deploying/trimming/fixing-warnings).
   Its reason names what keeps the members or why the path never runs:

   ```csharp
   [UnconditionalSuppressMessage("Trimming", "IL2070:UnrecognizedReflectionPattern", Justification = "Station is kept by the JSON context (2026-12-24).")]
   ```
4. **A suppression of something that appears only in some configurations sits inside the same `#if`,** because an editor otherwise shows it as unnecessary in the others.
   No build reports that ([IDE0079](https://learn.microsoft.com/en-us/dotnet/fundamentals/code-analysis/style-rules/ide0079)).
5. **A rule is turned off for the whole repository only when it contradicts a convention of this handbook or the shape of an outside API that the project follows, or reports nothing worth fixing here,** in the `.editorconfig` and with the reason in a comment, never to silence one place.
   Where two packages report the same thing, one of the two rules is off and the comment names the one that stays.
6. **Nullable annotations are correct, and nullable warnings are errors,** because a wrong annotation is a bug that somebody meets as a `NullReferenceException`.
   Do not silence one with `!` where a check or another type states the truth.
7. **The banned-symbol list holds what the code must not use,** one symbol for each line with the reason after it (RS0030), so the reader of the finding learns what to use instead.
   <!-- conventions-check: allow link-first-mention - The file can be missing -->
   `BannedSymbols.txt` binds every project except tests, and `BannedSymbols.Aot.txt` only one that is compatible with Native AOT, because LINQ and a lookup by reflection do no harm elsewhere.
   The build stops when the package with the analyser of the lists is missing, because they do nothing without it.
8. **The audit of the packages covers all of them, the indirect ones included** (`NuGetAuditMode` `all`), and its warnings are errors ([dependencies](080-security.md#dependencies)).
9. **Code that a generator of our own writes is analysed like code written by hand.**
   The generator writes what a person would write, and no rule is lowered for its files.
   The shared block of the `.editorconfig` treats every `*.g.cs` file as generated code, so a project whose own generator writes such files sets `generated_code = false` for their folders below the block.
   The output of the framework and of packages is exempt, because nobody here can change it.

## Reproducible builds

Two builds of one commit give the same files, so anybody can check that a release was made from its source.

1. **A date in the build comes from the commit, never from the clock.**
   The target `ResolveSourceDate` of the shared build files sets `SourceDateEpoch`, `SourceDateTime` and `SourceYear` and writes the year in place of `{year}` in `Copyright`.
   A build without the Git history, such as one in a container, gets the date through the variable `SOURCE_DATE_EPOCH`.
2. **A compiled file names no path of the machine that built it,** because such a path holds the name of a user and differs between two machines.
   The shared build files write `/_/` for the folder of the repository in every configuration but `Debug`, where a debugger needs the real path to find a breakpoint.
   Source Link uses the same name, so a debugger finds the source of a package, and a project that sets a `PathMap` for its own folders breaks that.
3. **A package carries the date of the source as the time of its files,** which the target `ResolveSourceDate` sets as `DeterministicTimestamp`, because two packs of one commit otherwise differ.
4. **A build reads only files of the repository and packages that the restore brought, never an address on the web,** because the same commit can otherwise build today and fail tomorrow.
   A file from the web is committed with its version, and a script updates it.

## Targets of our own

1. **A target has a name of its own and hooks in with `BeforeTargets`, `AfterTargets` or `DependsOnTargets`,** because of two targets with one name [only the last one exists](https://learn.microsoft.com/en-us/visualstudio/msbuild/how-to-extend-the-visual-studio-build-process), and nothing reports that.
   No project uses `PreBuildEvent` or `PostBuildEvent`, in which macros such as `$(ProjectDir)` are empty.
   The rule `project-file` of [the conventions check](../500-operations/010-text-checks.md#the-conventions-check) reports both, and the names of point 2.
2. **No build file uses a name of the SDK or of a package that starts with an underscore,** because [it is internal](https://learn.microsoft.com/en-us/visualstudio/msbuild/msbuild-properties), and a target that hooks into a name that is gone never runs.
   Where no public name exists, a waiver of the check says so and says what breaks when the name goes.
3. **A target that writes a file declares its `Inputs` and `Outputs`, or writes only when the content differs, and adds the file to `FileWrites`,** because a file that is written again makes every later step run again, and `clean` deletes only what `FileWrites` lists.
4. **A copied item uses `PreserveNewest` or `IfDifferent`, never `Always`,** for the same reason.

## Runtime Async

**Runtime Async is on wherever the target framework allows it** (`runtime-async=on` in `Features`, from .NET 11 on).
An `async` method that returns a `Task` or a `ValueTask` then has no state machine and appears under its own name in a stack trace.
A project with several target frameworks sets the switch only for those that can run it.
