---
title: Ready-made sources
type: reference
summary: The C# classes that a project compiles in from src/SharedCode instead of writing its own, how it compiles them in and what each of them needs.
audience: [agent, human]
covers: [src/SharedCode/**]
last_reviewed: 2027-01-02
status: current
---

# Ready-made sources

[src/SharedCode/](../../src/SharedCode/) holds small classes for work that many programs need.
Use one of them before you write such code yourself ([framework first](010-working-rules.md#framework-first)), because each one carries the cases that a first version misses.

Every type is `internal`, in the namespace `SharedCode.<Area>` of its folder, so it never becomes part of the public interface of a library.
A repository has only the files of the areas that it uses.
The sources come without their tests, because the same bytes give the same result everywhere.

## What is there

| Class | Folder | What it does |
|---|---|---|
| `FileRetryUtils` | `Files` | Moves and deletes files and folders, and tries again while another program, such as a virus scanner, holds one of them |
| `FileSaveUtils` | `Files` | Saves a file through a temporary file and a rename, so a failed or cancelled write leaves the old file. It does not create the folder |
| `ArchiveEntryUtils` | `Files` | Tells whether an archive entry stays inside the target folder, and whether it is encrypted. The caller decides what happens to a refused entry |
| `FolderPathUtils` | `Files` | Tells whether two texts name the same folder, and whether a path lies below a folder, with the rule for letter case that the caller gives |
| `DailyLogFileUtils` | `Logging` | Names the daily log files, and deletes old ones without following a link |
| `LogOutputExtensions`, `DailyLogOptions` | `Logging` | Adds a log file for each day and a console of one line for each entry. A size limit and the cleaning of foreign text are options that are off until a program sets them |
| `LogTextUtils` | `Logging` | Keeps a text from outside from adding a line of its own to a log |
| `PathPrivacyUtils` | `Telemetry` | Replaces a folder in a text, such as the user profile directory, before the text leaves the computer |
| `StackTraceFingerprintUtils` | `Telemetry` | Builds the grouping key of an error report. A change of its result opens every known crash as a new issue |
| `SentryScrubUtils` | `Telemetry` | Applies a replacement of paths to a Sentry event and a breadcrumb. The caller gives the replacement and drops the breadcrumbs that it does not want |
| `TaskTracker` | `Tasks` | Keeps the tasks that nobody awaits, hands their failures to the program and waits for them at its end |
| `PublicAddressUtils` | `Network` | Tells whether an IP address is on the public internet, by a list that errs on the side of refusing |
| `AddressConnectionUtils` | `Network` | Connects to the first of some checked addresses that answers, and never resolves a name |
| `ErrorReportUtils`, `ErrorReport`, `ReportedException`, `ErrorReportContext` | `Errors` | Turns an exception, its inner ones and the versions of the program and the system into a JSON text that the user can read and save. The caller decides what the dialogue says and where the file goes |
| `SequentialRunner` | `Threading` | Runs one piece of asynchronous work at a time, such as a dialogue, and ends the turn also when the work fails. Work that asks the same runner for a turn never ends |
| `ReportingSynchronizationContext` | `Threading` | Reports what an asynchronous command throws on the thread of a window, which would otherwise end the program. The caller gives the queue and the report |
| `AppInstanceUtils` | `WinUi` | Hands a second start over to the instance that runs already. The key stays the same in every version |
| `ContentLoadUtils` | `WinUi` | Waits until the content of a window is on the screen, which a dialogue needs |
| `WindowThemeUtils` | `WinUi` | Gives the content of a window and the buttons in its title bar the same theme |
| `GenericDialogue` | `WinUi` | A dialogue of a title, a text and buttons in the default style |
| `TemporaryFolder` | `Testing` | A folder of one test, which goes with its read-only files and never through a link |
| `FolderLink` | `Testing` | Creates a link to a folder that needs no extra right |
| `FakeHttpHandler`, `HttpSeenRequest` | `Testing` | A handler that records each request and answers as the test says |
| `FakeHttpClientFactory` | `Testing` | Hands out clients on one handler |
| `ReadOnlyStream` | `Testing` | The base of a stream that can only be read, like one from a network |
| `RepositoryFolder` | `Testing` | The folder that holds the solution file, for a test that reads a file of the repository |

## Compile them in

A project compiles the files into its own assembly.
No project of their own is made for them, which would add an assembly to the program and its packages to every user of it.

```xml
<ItemGroup>
  <Compile Include="../../src/SharedCode/Files/*.cs" LinkBase="SharedCode/Files" />
</ItemGroup>
```

1. **One assembly of a program compiles a file.**
   A second copy of the same type gives the warning CS0436 wherever both are seen.
   The projects above that one see the types through `InternalsVisibleTo`.
   They then also see the class `ThisAssembly` that the package of this name generates there, which clashes with their own, so that assembly sets the property `ThisAssemblyNamespace` to a namespace of its own.
2. **A project can take single files,** and then takes what they use too:
   - `FileSaveUtils` uses `FileRetryUtils`, and `ArchiveEntryUtils` uses `FolderPathUtils`.
   - `LogOutputExtensions` uses the three other files of `Logging`, and needs the packages `NReco.Logging.File` and `Microsoft.Extensions.Logging.Console`.
     `DailyLogOptions` needs `NReco.Logging.File` too.
     `DailyLogFileUtils` and `LogTextUtils` need nothing beyond the framework.
   - `SentryScrubUtils` needs the package `Sentry`, so a project without it takes the other files of `Telemetry` one by one.
   - The four files of `Errors` belong together.
     Those of `Threading` need nothing beyond the framework, and each of them can be taken alone.
   - The folder `WinUi` needs the package `Microsoft.WindowsAppSDK.WinUI`, so the project of the application compiles it.
     `GenericDialogue` is a view with a second file, which needs a line of its own in the project file.
     A project with WinUI has a handbook page with the rules for it, and that page shows the line.
   - `FakeHttpHandler` uses `HttpSeenRequest`.
     `FakeHttpClientFactory` needs the package `Microsoft.Extensions.Http`.
3. **The SDK of .NET 11 or later compiles them.**
   `ArchiveEntryUtils` needs .NET 11 as the target too, because the encryption of an entry is new there.
   The folder `Testing` also compiles for .NET 10.
4. **The analysers report nothing in these files.**
   [.editorconfig](../../.editorconfig) marks the folder as generated code.
   Some rules of SonarAnalyzer report in generated code all the same, such as S1481, and the classes give them nothing to report.
   The warnings of the compiler and of trimming still count.

## Change one

Do not edit a file of the folder, because the next update replaces it.
When a class does not fit, write what the program needs beside the folder.
A fault in a class is corrected at its source, never here.
