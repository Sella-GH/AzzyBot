---
title: Move to a new .NET major version
type: guide
summary: How a repository moves to a new .NET major version - readiness, six phases in a fixed order, the release freeze, rules for every phase, the close-out and how to check the result.
audience: [agent, human]
last_reviewed: 2026-12-26
status: current
---

# Move to a new .NET major version

This guide takes a repository from one .NET major version to the next.
A new major version is never a dependency update, so no automatic pull request carries it.
The steps that are particular to the project, such as those for a server or an installer, belong into a page of the project.

## Before you start

- The new SDK is generally available and installed next to the old one.
- The owner has agreed to the move, its order and its exceptions.
- The baseline is known: the build has 0 warnings and the tests pass before the first change, so a later finding comes from the move.
- The work is planned in small slices, one pull request for each phase, in a plan under `docs/800-plans/`.

## Steps

### Check the readiness

Check this again for every open point when the phase that needs it starts.

- **Open an issue for the move** with a checkbox for each phase.
- **Compare the dates of support** of the old and the new version, and decide with them which target frameworks stay.
- **Read the [release notes](https://github.com/dotnet/core/tree/main/release-notes)** of the `dotnet/core` repository, with the known issues and the supported systems, and the lists of breaking changes on Microsoft Learn.
  Where the two disagree, `dotnet/core` wins, because it is written with the release.
- **Read there also the notes for each area** (libraries, runtime, SDK, ASP.NET Core, EF Core), the package versions and the list of API changes in `api-diff/`, because the summary does not repeat their details.
  A later preview can take back what an earlier one announced, so the notes of the release count, and in doubt the installed SDK decides.
- **Check the tools:** the runner images, the action that sets up the SDK, the editors and every tool that loads the compiler.
- **List every package whose version follows .NET** and find out whether it works on the new version.
  For one that does not, take a release that fixes it, then a small replacement, then wait, in this order.
  Write the choice into the pull request.

### Move in phases

Each phase starts after the one before has merged, and each branch starts from the current `main`.
No phase is skipped, and no branch is carried over into the next phase, because a fault can then be traced to one phase.
The branch is named `dotnet-<major>/<phase>-<slug>`, such as `dotnet-12/2-packages`, instead of the form in [commits and pull requests](040-commits-and-prs.md), because the list of branches then shows how far the move is.

| Phase | What changes |
|---|---|
| 1. SDK and target frameworks | `global.json`, the target frameworks, the code behind `#if` and polyfills for a dropped framework, and what the SDK, the runtime and the compiler break <!-- conventions-check: allow link-first-mention - The file can be missing --> |
| 2. Packages that ship with .NET | The `Microsoft.Extensions.*`, ASP.NET Core, EF Core and `System.*` packages, and the packages of others that follow them |
| 3. Language version | The new language features and the rules for them |
| 4. New APIs | APIs of the framework that replace code of our own |
| 5. Release | The release and, where there is one, the roll-out |
| 6. Close-out | The search for leftovers, the documents and the plan |

Phase 1 also changes the runtimes that the checks install, so that the tests run on every target framework.

**The SDK and the packages are separate phases.**
The old packages run on the new runtime, so a failure in phase 1 comes from the SDK, the runtime or the compiler, and a failure in phase 2 from a package.
Phase 1 touches a package only when the new target framework forces it.

**A package that another repository uses moves its target framework after its consumers.**
A consumer on the new version can use the old package, and a consumer on the old version cannot use the new one.

### Keep the rules of every phase

- **Release nothing between the merge of phase 1 and the merge of phase 2,** so no release carries both changes and a fault can be traced to one of them.
  Start phase 2 as soon as phase 1 has merged.
  How a fix that cannot wait gets out depends on where the releases come from:

  | Releases come from | What to do |
  |---|---|
  | `main` only | With the agreement of the owner, revert phase 1, release the fix, and bring phase 1 back with its full validation |
  | Release branches | Fix it on `main` first and take it over to the release branch. Cut no new release branch while the move is open, and do not move an existing one |

- **Delete the reference to a package that has joined the framework** (NU1510) instead of suppressing the warning, because the reference would pin an old copy.
- **Fix a new analyser finding.**
  A [suppression](050-writing-style.md#comments) that has become unnecessary goes.
- **Go through the breaking changes by reading the code,** not only by searching it.
  Fix each one or show that it does not apply, with a test where the area has tests.
- **Remove an override of our own when the new SDK brings the value,** and confirm in the `project.assets.json` of the project or a binary log that the new value is used.
  With `UseArtifactsOutput` that file is in `artifacts/obj/<project>/`.
- **Restore once from an empty package cache,** because a version that only the local cache holds hides a missing one.
- **Run the product and not only its tests,** published the way that users get it.
- **Date every fact that comes from a source and link the source,** because the facts of a new version change with every servicing release.
- **End a series of builds with `dotnet build-server shutdown`,** because a server of the old SDK can stay and be used again.
  Do so only when no other session builds on the machine, because it stops the servers of all of them.

### Close the move

- Search the repository for what the move left behind, and fix it:

  ```bash
  git grep -n -i -E "net<old>\.0|NET<old>_0|\.NET <old>|<old>\.0\.[0-9]+|C# <old language version>|dotnet-<new>/" -- ':!CHANGELOG.md' ':!**/Migrations/**'
  ```

  Changelogs and other history stay as they are.
  So do old migrations of EF Core, because each records the version that made it, and the model snapshot gets the new version with the next migration.
  Expect false hits, such as versions of the Windows SDK and address ranges.
- Check that the documents, the skills and the dev container name the new version.
- Write what the move taught into this guide or, where it concerns only the project, into a page of the project.
- Delete the plan and close the issue with links to its pull requests.

## Check the result

- The search of the close-out finds only history.
- The build has 0 warnings, and the tests pass on every target framework.
- A package holds one folder for each target framework and names only those in its dependencies.
- The newest release is a build of the new version.
