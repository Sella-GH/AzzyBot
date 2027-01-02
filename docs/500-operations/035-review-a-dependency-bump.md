---
title: Review a dependency bump
type: runbook
summary: The commands and steps of this repository for the review of a release of a dependency, from the release notes to the validation beyond the local check.
audience: [agent, human]
covers: [Directory.Packages.props, Shared.Packages.props, Directory.Build.props, global.json, ubuntu.Dockerfile, alpine.Dockerfile, docker-compose.yml, docker-compose.dev.yml, scripts/tool-pins.json, scripts/tool-pins-project.json, .github/workflows/**, .github/dependabot.yml, .github/codeql/codeql-config.yml]
last_reviewed: 2026-12-28
status: current
---

# Review a dependency bump

Use this runbook for the commands of the skill [review-dependency-release](../../.agents/skills/review-dependency-release/SKILL.md), whenever a dependency has a new release or Dependabot opens a pull request for one.
Follow it from the top and skip no check.

**Last run:** Passed on 2026-12-28 for an analyser and two actions, without an image and without a run of the bot, which none of them touches.

## Before you start

- Read [AGENTS.md](../../AGENTS.md), [CI and the workflows](005-ci.md) and the [facts for the review](../400-reference/055-dependency-review.md).
- Run every command from the root of the repository.

## Where the release notes are

1. Find the notes of every version in the range:
   - **DSharpPlus:** the nightly builds have no release notes.
     Each package names the commit that it was built from, so read the commits between the old and the new one:

     ```bash
     curl -s https://api.nuget.org/v3-flatcontainer/dsharpplus/<version>/dsharpplus.nuspec
     gh api repos/DSharpPlus/DSharpPlus/compare/<old commit>...<new commit> --jq ".commits[].commit.message"
     ```

   - The other packages, the tools and the actions publish releases or a changelog in their repository.

   **Expect:** notes or commits for every version in the range, not only for the newest one.
   **Otherwise:** compare the tags of the repository for a version without notes.
2. List the versions of a package:

   ```bash
   curl -s https://api.nuget.org/v3-flatcontainer/<id in lower case>/index.json
   ```

   **Expect:** a list of every version.
   **Otherwise:** the name is wrong, or the package comes from another registry.

## Move a pin of a tool

[scripts/tool-pins-project.json](../../scripts/tool-pins-project.json) holds the tools of this project and [scripts/tool-pins.json](../../scripts/tool-pins.json) the other ones ([the pinned tools](170-pinned-tools.md)).

1. List the pins that are behind:

   ```bash
   pwsh scripts/Update-ToolPin.ps1 -Check
   ```

   **Expect:** one line for each pin that is behind, with the page of the release, and the count.
   **Otherwise:** `Failed:` names the request that gave no answer, so sign in with `gh auth login` when the limit is reached.
2. For a tool of `scripts/tool-pins-project.json`, read the notes of the versions in between and move the pin.
   The pins of `scripts/tool-pins.json` stay, because they belong to the general scripts and move together with them.

   ```bash
   pwsh scripts/Update-ToolPin.ps1 -Tool <tool>
   ```

   **Expect:** `<tool>: <old version> to <new version> in scripts/<file>.`
   **Otherwise:** nothing is written.
   Run it again after a checksum mismatch, and leave the pin alone when the mismatch stays.

## Placement

1. Find where the package sits and which version is resolved:

   ```bash
   git grep -n "<package>" -- "*.props" "*.csproj"
   dotnet package list --project AzzyBot.slnx --include-transitive
   dotnet nuget why AzzyBot.slnx <package>
   ```

   **Expect:** the pin, the version and the chain that brings it.
   **Otherwise:** nothing resolves the package, so nothing here uses it, and the report says so.
2. List the advisories:

   ```bash
   dotnet package list --project AzzyBot.slnx --vulnerable --include-transitive
   ```

   **Expect:** no vulnerable package.
   **Otherwise:** raise the package before the change merges.
3. List the deprecated packages, because the advisories hold only weaknesses that are known:

   ```bash
   dotnet package list --project AzzyBot.slnx --deprecated
   ```

   **Expect:** no deprecated package.
   **Otherwise:** the package gets a replacement or an issue.

## Inventory

1. Find what the repository uses of the dependency:

   ```bash
   git grep -n -E "<namespace, type, option or command of the dependency>" -- src
   ```

   **Expect:** the files, options and members that use it.
   **Otherwise:** nothing uses it, so say so and stop.
2. Read the place where it is used most:
   - **DSharpPlus:** [src/AzzyBot.Bot/Commands](../../src/AzzyBot.Bot/Commands), the services that send messages and [IServiceCollectionExtensions.cs](../../src/AzzyBot.Bot/Extensions/General/IServiceCollectionExtensions.cs), where a new version can change commands, checks and registration.
   - **Lavalink4NET:** [MusicStreamingService.cs](../../src/AzzyBot.Bot/Services/MusicStreaming/MusicStreamingService.cs), and [application.yml](../../src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml) for what the server has to offer.
   - **Entity Framework Core and Npgsql:** [src/AzzyBot.Data](../../src/AzzyBot.Data), where a new version can change the model and so ask for a migration.
   - **NCronJob:** the jobs in [src/AzzyBot.Bot/CronJobs](../../src/AzzyBot.Bot/CronJobs) and their registration.

   **Expect:** a list of the members, options and rules in use, to hold against the release notes.
   **Otherwise:** for a dependency that the list does not name, read the files of step 1.

## Workarounds

1. List what the repository carries because of a dependency:

   ```bash
   git grep -n -i -E "hack|workaround|temporary|until .* (fixed|released)|github\.com/[^ ]+/(issues|pull)/[0-9]+" -- src "*.props" "*.Dockerfile" .editorconfig
   ```

   **Expect:** the hits, each with a reason or a removal condition.
   **Otherwise:** a hit without a reason is a finding of its own.
2. Compare the [known workarounds](../400-reference/055-dependency-review.md#workarounds) with the release.

   **Expect:** no removal condition is met.
   **Otherwise:** remove the workaround and its row in a pull request of its own, and prove that its case works without it.

## Apply

1. Apply what fits the repository, by these rules:
   - **Dependabot branch:** merge `main` into it first.
     When the diff shows a whole file as changed, `git add --renormalize <file>` stores it with the line endings of [.gitattributes](../../.gitattributes).
   - **DSharpPlus:** raise all its packages to the same nightly build.
   - **New package:** pin it where [Placement](../400-reference/055-dependency-review.md#placement) says, check its licence and its own dependencies, and name it as a call-out in the pull request ([framework first](../000-handbook/010-working-rules.md#framework-first)).
   - **Changelog:** a new version gets a line in the `## Unreleased` section of [CHANGELOG.md](../../CHANGELOG.md) only when a user notices it ([the changelog](../000-handbook/090-community-files.md#the-changelog)).

   **Expect:** the diff holds only what a finding of the review asks for.
   **Otherwise:** move the rest to a pull request of its own.
2. Change a version only on request, together with the dependencies that move with it.

   **Expect:** the restore succeeds, and step 1 of [Placement](#placement) shows the new version.
   **Otherwise:** another package holds the old version back.

## Validation

1. Push the branch, open its pull request and wait for [the checks](005-ci.md#the-gate-of-main), which run the [local check](030-local-check.md) on GitHub:

   ```bash
   gh pr checks <number> --watch
   ```

   **Expect:** both checks pass.
   **Otherwise:** fix the finding that the failed step names.
2. Check what the local check does not:
   - The publish output of the base branch and of the branch, with `dotnet publish src/AzzyBot.Bot -c Release -o <folder>`: the files that went out and came in, and the size.
   - An image, when a base image or a package with native parts changed: `docker build -f ubuntu.Dockerfile -t azzybot:local .`, and the same with [alpine.Dockerfile](../../alpine.Dockerfile).
   - The running bot: start it as in [the setup](../200-development/005-setup.md), use a command of each part that the dependency touches and read the log.
   - For an action, name the workflows that use it and did not run.

   **Expect:** no new warning, and only differences that the release explains.
   **Otherwise:** fix the finding, or keep the old version and give the reason in the report.
3. Name in the report which of these ran, on which system, and what was not verified.

   **Expect:** every check of step 2 is named as passed or as not run.
   **Otherwise:** run what is missing, or say why it cannot run here.

## Afterwards

1. Update the document that lists the version or the fact, and the **Last run** line of this runbook.

   **Expect:** no document names the old version as the current one.
   **Otherwise:** correct it in the same pull request.
