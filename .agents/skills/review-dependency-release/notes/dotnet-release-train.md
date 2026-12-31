# The .NET release train and the SDK

<!-- conventions-check: allow link-first-mention - The file can be missing -->
These notes cover `Microsoft.Extensions.*`, `Microsoft.Data.*`, `Microsoft.AspNetCore.*`, `Microsoft.EntityFrameworkCore.*`, `System.*` and the SDK in `global.json`.

## Where the notes are

- The packages of the train have no notes of their own.
  Read the notes of each servicing release in the range in [dotnet/core](https://github.com/dotnet/core/tree/main/release-notes), which list the packages, and the pages *What's new* for a feature release.
- The SDK 11.0 has no release on GitHub.
  A comparison of two tags of `dotnet/sdk` counts its merges too and lists only 250 commits, so take the changes of the SDK from the commit list of the Dependabot pull request.

## What moves together

- The packages of one release ship on the same day with the same version, so one property holds it and a new package of the train uses that property too.
- `Microsoft.Extensions.Http.Resilience`, `Microsoft.Extensions.Caching.Hybrid` and the other packages of `dotnet/extensions` have release days of their own.
  Read the releases of that repository for them and give them a property of their own, because their version can be equal to the one of the runtime without being the same release.
- An analyser or a generator that is built in the repository uses the Roslyn packages of the pinned SDK.
  One that is built against a newer Roslyn does not load in the compiler.

## What to look at

- **Entity Framework Core:** a new version can change the code that a new migration generates, and never an existing migration.
  Since version 11 the Tools package no longer brings the Design package, so a project that creates migrations references both with `PrivateAssets="all"`.
- **Code that wraps an endpoint of the framework:** compare the source of that endpoint between the two release tags, because a new field can go past the wrapper.
- **Native AOT:** publish once with the new version, because a new trimming warning appears only there.
