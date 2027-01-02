---
title: C# rules for apps
type: rules
summary: Kind folders with areas, constants, names of helpers, one-line XML summaries, building and publishing, asynchronous code, applications for Windows and versions.
audience: [agent, human]
last_reviewed: 2026-12-26
status: current
---

# C# rules for apps

These rules apply to an application, a service or a tool whose code nobody installs as a package, on top of the general C# pages.
All its callers are in the repository, so they can change together.
The rules for a window, its settings and the files that a desktop application writes are in the page *Interface rules*, in a project with a window.
The rules for a database are in the page *SQL and databases*, in a project with a database.

## Folders and names

1. **The folders are kind folders, each divided into the same areas:** `Services/<Area>/`, `ViewModels/<Area>/`, `Models/<Area>/`.
   An application has many types of the same kind, and a reader who knows the kind and the area finds the file.
   `Logging/` and `Serialization/` are kind folders too.
2. **No file sits at the root of a kind folder** but in `Constants/`, whose classes are each named for their area.
   What several areas use goes into the area `General`, so the root does not collect what nobody sorted.
   In `Database/`, the entities stand in `Entities/<Area>/`, but the context stays at the root and the migrations stay together in `Migrations/`, because both serve every area.
3. **A namespace follows its folder** (IDE0130), so no second list of where a type lives is needed.
4. **A static helper ends in `Utils`, one in a shared project in `SharedUtils`,** so a call shows where the helper comes from.
   A helper is a static class whose methods any part of the program could call, such as `PathUtils`, and a folder `Utilities/` holds nothing else.
   A static class that does a part of the program's own work, such as `ManifestParser`, is no helper and is named for what it does.
   A helper with state is named for what it is.
5. **A view ends in its kind** (`Page`, `Window`, `Dialogue`), so it is not mistaken for the model behind it.
6. **A markup file of the interface holds one page, window, dialogue, control or set of shared styles,** so each has [one job](070-code-layout.md#one-job-per-file).
   A second job goes into a control, and styles that several views use into a file of their own.
7. **A small result with several values is a `readonly record struct` in `Structs/<Area>/`, and one that is large or holds a collection is a `sealed record class` in `Models/<Area>/`,** so the folder says whether a value is copied or shared.
   The struct is `partial` only with `[GeneratedBindableCustomProperty]`, which [a `Binding` or `DisplayMemberPath` needs](https://github.com/microsoft/CsWinRT/blob/master/docs/aot-trimming.md) to reach its properties, because `x:Bind` works without generated code in the type (MA0204).
   The [records and structs](100-csharp-language.md#records-and-structs) have their form there, and no limit in bytes decides what is small.

## Constants

1. **A limit, a threshold or a tuning value that more than one type could need goes into an `<Area>Constants` class in `Constants/`,** and not into a type beside its first user.
   All values of an area can then be read and changed in one place.
   The sources of the page *Ready-made sources*, in a project that has them, keep such a value in the class that owns it (decided on 2027-01-02), because the project names each file that it compiles in, and a file of constants would be one more to name.

## XML documentation

1. **A comment is a one-line `<summary>` and the tags that the compiler asks for.**
   The reader has the code at hand, so a longer text repeats it and goes stale.
2. **No `<remarks>`.**
   A real constraint goes into a short comment at the code that it concerns, where the person who changes that code sees it.
3. **A `<param>` or `<returns>` stays only where it says what the signature cannot,** such as a unit, a precondition or what `null` means.
   The compiler reports a method that documents only some of its parameters (CS1573), so a method that needs one documents all of them.

## Building and publishing

1. **Decide between build environments at compile time** (`#if DEBUG`, `#else`) in an application with Native AOT, so the code of the other environments is not in the binary.
   A change inside such a branch is built in the configuration that contains it, because the others do not compile it.
2. **`dotnet build` checks a change, and `dotnet publish` makes what ships.**
   A publish with Native AOT takes minutes, so it is no check for every change.
   `dotnet run` hands an option that it does not know, such as `--nologo`, to the program without a message, so the options of the program stand after `--` and those of the command before it.
   A program that brings its runtime along sets `PublishSelfContained` and not `SelfContained`, because [that one](https://learn.microsoft.com/en-us/dotnet/core/project-sdk/msbuild-props) also changes the build.
3. **Output goes to `artifacts/`,** so one folder can be deleted to start clean.
   In a repository with an application for Windows, a build for a platform has a folder of its own there, such as `debug_x64`, because in a shared one it keeps the native libraries of the other platform and the program does not start.
4. **What ships holds no XML documentation file.**
   The compiler writes the file only because its check for unnecessary `using` directives needs it, so the shared build files remove it from the output of every project that is no package.
5. **An embedded file that is no `.resx` file sets `WithCulture="false"` or names its `Culture`** (`project-file`), because the build otherwise reads one from the file name, and `words.de.txt` then lands in the satellite assembly for German without a message.
6. **A release of a program with Native AOT keeps its native symbol file** (`.pdb`, `.dSYM` or `.dbg`) **in a private place and never ships it,** because only that file turns an address in a crash report into a method and a line.
   In a private repository this place is the release on GitHub, in an archive of its own whose name ends in `-symbols`, because it then stays as long as the release does and nobody takes it for the program.
   It adds the names of fields, parameters and variables and the numbers of lines to what the program already shows, but no source code.
   The lines of our own code are in that file only while the assemblies have symbols, so a release with Native AOT builds them with `DebugType` `embedded`.
   `PublishAot` stands in `Directory.Build.props` for that, because a referenced library without it has no symbols.
   A release without Native AOT has `none`, because its assemblies ship and would carry the names of files and variables and the numbers of lines.
7. **A release holds the notices of the packages in it,** because most licences ask that their text goes along with the software.
   [Third-party notices](../500-operations/070-third-party-notices.md) says how the file is written.
8. **A program with Native AOT holds the line numbers of its code** (`StackTraceLineNumberSupport`), because an exception in a log or a report then names file and line without the symbol file.
   The shared build files of an application for Windows set it, and any other program sets it in its project file.
   It needs the symbols in the assemblies, and a crash in native code still needs the symbol file.

## Asynchronous code

**An `await` carries no `ConfigureAwait(false)`.**
The code after it often needs the thread of the interface, and a service has no synchronisation context to avoid.
The other rules are in [Asynchronous C# code](250-csharp-async.md).

## Applications for Windows

**A program with Native AOT links with `/DEPENDENTLOADFLAG:0x800`.**
Windows then loads the libraries that the program needs at the start only from its system folder, and not a planted one beside the program.
The shared build files set the switch.
A program that needs such a library from its own folder sets `LoadImportsFromSystemFolder` to `false`, with the reason.

## Versions

An application has no public API to measure a version by, so what a user notices decides the level of its semantic version.

| Level | When |
|---|---|
| Major | A user loses something or has to act: data no longer opens in the version before, a feature is gone, or the system requirements rise |
| Minor | Something new that a user can use, or a compatible move of the platform |
| Patch | Only fixes, updates of dependencies and internal changes |

1. **The highest level among the changes since the last release decides,** so no change hides behind a smaller one.
2. **A pre-release adds a suffix to the version that it leads to,** such as `-beta.1`, so it sorts before that version.
