---
title: Third-party notices
type: reference
summary: When New-ThirdPartyNotice.ps1 runs, its parameters and exit codes, where the licence text of a package comes from and how to add a missing one.
audience: [agent, human]
covers: [scripts/New-ThirdPartyNotice.ps1, scripts/ThirdParty*.psm1, scripts/licences/.gitignore, scripts/licences/spdx/*.txt]
last_reviewed: 2026-12-25
status: current
---

# Third-party notices

[New-ThirdPartyNotice.ps1](../../scripts/New-ThirdPartyNotice.ps1) writes the licence texts of the NuGet packages that a release holds into one file, which ships with the release.
It reads only packages and packs, so a file that the release takes from elsewhere needs its notice by hand.

## When to run it

Run it after the publish of a release, once for each runtime identifier, and before the next publish.
The restore of a publish writes the packages of its runtime identifier into `project.assets.json`, and the next one overwrites that file.

```bash
pwsh scripts/New-ThirdPartyNotice.ps1 -Project <project file> -Runtime <runtime identifier> -Output <notices file> -Product '<product name>' -ProductLicence '<sentence>'
```

## Parameters

| Parameter | Meaning |
|---|---|
| `-Project` | The project file that was published |
| `-Runtime` | The runtime identifier of the publish, such as `win-x64` |
| `-Output` | The file to write. Its folder is made when it is missing |
| `-Product` | The name in the heading |
| `-ProductLicence` | The sentence about the licence of the product itself, at the start of the introduction. None by default |
| `-OptionalPack` | Wildcards of the names of installed packs, such as those of a workload. Commas separate several, and one that finds no pack gives a warning. None by default |

## What it lists

| Source | Listed |
|---|---|
| The targets of the runtime identifier in `project.assets.json`, whose path MSBuild gives | Every package, also one that only the build uses, such as an analyser, because a notice too many does no harm and a missing one does |
| `downloadDependencies` of `project.assets.json` | The runtime and compiler packs of the publish, which hold what Native AOT compiles into the program |
| `-OptionalPack` | Every installed version of each pack that a wildcard names. The restore output does not name these packs |

A project of the repository is no package and is not listed.
A package is looked up in the package folders of the restore, then in `NUGET_PACKAGES`, then in `~/.nuget/packages`, and a pack also in the `packs` folder of each dotnet root.
The dotnet roots are `DOTNET_ROOT`, the folder of the `dotnet` command and `~/.dotnet`, where an SDK whose own folder the user cannot write keeps the packs of its workloads.

## Where a text comes from

The first of these that exists is the licence of a package:

1. The files of its folder whose name starts with `LICENSE`, `LICENCE` or `COPYING`, and the file that its nuspec names as its licence.
2. For an SPDX expression in the nuspec, the file `scripts/licences/spdx/<expression>.txt` with the copyright line of the nuspec, or its authors without one.
   A missing file stops the script, also when the next source has a text.
3. The file `scripts/licences/packages/<id>.txt`, for a package that only links to its licence.
4. The address of the licence that the nuspec names.

A package without any of these stops the script, and an optional pack is left out with a warning.

The id, the expression and the name of the licence file come from outside and become a part of a path.
So the script also stops at each of these:

- An id with another character than a letter, a digit, `_`, `.` and `-`.
- An expression with another character than a letter, a digit, a space, `.`, `+`, `-`, `(` and `)`.
- A licence file outside the folder of the package.

The files whose name starts with `NOTICE`, `THIRD-PARTY-NOTICES` or `ThirdPartyNotices` follow the licence.
They hold the licences of what the package contains itself, so they never take the place of its own one, and a package with nothing else stops the script too.

## Add a text

A message of the script names the file that is missing.

| Missing | Add | Holds |
|---|---|---|
| The text of an expression | `scripts/licences/spdx/<expression>.txt`, spelled as the message has it | The text of the licence from the [list of licences of SPDX](https://spdx.org/licenses/), without a copyright line. A title `MIT License` stays the first line |
| The text of a package | `scripts/licences/packages/<id>.txt`, the id in lower case | The licence text of the package, with its source, so that somebody can compare it again |

The texts for `MIT` and `Apache-2.0` come with the script, in [scripts/licences/spdx/](../../scripts/licences/spdx/).
The spelling check and the dash rule leave these files as their authors wrote them.
[scripts/licences/.gitignore](../../scripts/licences/.gitignore) keeps the texts of packages in Git, although the usual rule for NuGet folders, `**/[Pp]ackages/*`, matches them.

## The file

The file has a heading, an introduction and each licence text once, below the packages that share it.
It is sorted, holds no time and is UTF-8 without a byte order mark with LF, so equal inputs give an equal file.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | The file is written |
| 1 | It is not written, and the line that starts with `Failed:` says why. For example, the restore output or its target for the runtime identifier is missing, or a package has no licence text |

A file of an earlier run stays after a failure, so a release stops on the exit code.

## Related

- [C# rules for apps](../000-handbook/140-csharp-apps.md)
