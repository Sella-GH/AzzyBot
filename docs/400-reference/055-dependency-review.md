---
title: Dependency review
type: reference
summary: This repository's facts for the dependency release review, namely what the review covers, where versions are pinned, what the repository lacks and the known workarounds.
audience: [agent, human]
covers: [Directory.Packages.props, Shared.Packages.props, Shared.Build.*, global.json, ubuntu.Dockerfile, alpine.Dockerfile, docker-compose.yml, docker-compose.dev.yml, scripts/tool-pins.json, scripts/tool-pins-project.json, .github/workflows/**, .github/dependabot.yml, .github/codeql/codeql-config.yml, .config/dotnet-tools.json]
last_reviewed: 2026-12-28
status: current
---

# Dependency review

This is the profile of this repository for the skill [review-dependency-release](../../.agents/skills/review-dependency-release/SKILL.md).
It holds the facts, the skill holds the method, and the commands and steps are in the [runbook](../500-operations/035-review-a-dependency-bump.md).

## Scope

The skill covers every dependency whose version is pinned in the repository, wherever [Placement](#placement) says it is pinned.

What goes through another flow:

| Dependency | Flow |
|---|---|
| A new major version of .NET | [The move to a new .NET major version](../000-handbook/150-dotnet-major-move.md) |
| A new minor or major version of a package | A task of its own ([dependencies](../000-handbook/010-working-rules.md#dependencies)) |

A new nightly build of DSharpPlus is reviewed with this skill, because this repository follows the nightly builds ([DSharpPlus](../000-handbook/145-code-rules-of-azzybot.md#dsharpplus)).

Read [AGENTS.md](../../AGENTS.md) first, then [the code rules of the bot](../000-handbook/145-code-rules-of-azzybot.md).

## Placement

| Kind | Where | Moves together with |
|---|---|---|
| `DSharpPlus`, `DSharpPlus.Commands`, `DSharpPlus.Interactivity` | [Directory.Packages.props](../../Directory.Packages.props) | Each other, on the same nightly build |
| `Lavalink4NET.DSharpPlus.Nightly` | `Directory.Packages.props` | DSharpPlus, when the new version asks for a newer nightly |
| `Microsoft.EntityFrameworkCore.*`, `Microsoft.Extensions.*` | `Directory.Packages.props` | Each other, and `dotnet-ef` in [.config/dotnet-tools.json](../../.config/dotnet-tools.json) |
| `Npgsql.EntityFrameworkCore.PostgreSQL` | `Directory.Packages.props` | The major version of Entity Framework Core |
| The analysers and the test packages of [Shared.Packages.props](../../Shared.Packages.props) | That file, whose next version brings the new ones | The `Roslynator` packages with each other |
| Every other package | `Directory.Packages.props` | Nothing |
| The .NET SDK | [global.json](../../global.json) | The tags of the base images, on a new major version |
| The base images of .NET | [ubuntu.Dockerfile](../../ubuntu.Dockerfile) and [alpine.Dockerfile](../../alpine.Dockerfile), each with its digest | The major version of .NET, and the version of Alpine in both stages |
| PostgreSQL image | [docker-compose.yml](../../docker-compose.yml), and with its digest [pull-request.yml](../../.github/workflows/pull-request.yml), [checks.yml](../../.github/workflows/checks.yml) and [sonarcloud.yml](../../.github/workflows/sonarcloud.yml) | Each other |
| Lavalink image | `docker-compose.yml` | Nothing |
| A tool of the checks | [scripts/tool-pins.json](../../scripts/tool-pins.json) and [scripts/tool-pins-project.json](../../scripts/tool-pins-project.json) | The hash of each platform, or of the package of a PowerShell module, which [Update-ToolPin.ps1](../../scripts/Update-ToolPin.ps1) writes with the version |
| An action | A full commit SHA in the workflow with its version in a comment | Nothing |
| The query packs of CodeQL | [.github/codeql/codeql-config.yml](../../.github/codeql/codeql-config.yml) | Each other |

A package with a known vulnerability shows in the audit of each restore, which covers the packages that others bring, too.

## What this repository does not have

An item that needs one of these does not apply, however convenient.

| Not here | Because |
|---|---|
| Tests against Discord, AzuraCast, Lavalink or a database | A change of what the bot does there is proven with a run of the bot ([test](../200-development/015-build-and-test.md#test)) |
| A web server or an HTTP endpoint of its own | The bot only calls out, to Discord, AzuraCast, Lavalink and GitHub |
| Native AOT or trimming | The images run the framework-dependent output on the .NET runtime |
| Reflection-based JSON | [Shared.Build.targets](../../Shared.Build.targets) switches it off, so every serialised type has generated code |
| A user interface besides Discord | Everything a person sees is a message of the bot |

## Workarounds

The commands that find the workarounds are in the [runbook](../500-operations/035-review-a-dependency-bump.md#workarounds).

| Workaround | Where | Removal condition |
|---|---|---|
| `GenerateDocumentationFile` is on | [Shared.Build.props](../../Shared.Build.props) | [roslyn issue 41640](https://github.com/dotnet/roslyn/issues/41640) is fixed |
| `CA1034` is suppressed on the classes with extension blocks | The `Extensions` folders under [src/](../../src) | [sdk issue 51681](https://github.com/dotnet/sdk/issues/51681) is fixed |
| `StopAsync` of the Discord host does nothing | [src/AzzyBot.Bot/Services/Discord/DiscordBotServiceHost.cs](../../src/AzzyBot.Bot/Services/Discord/DiscordBotServiceHost.cs) | `DiscordClient.Dispose` no longer throws after a disconnect |

## Notes

What earlier reviews taught about a dependency.

| Dependency | Notes |
|---|---|
| DSharpPlus | [The code rules of the bot](../000-handbook/145-code-rules-of-azzybot.md#dsharpplus) |
| Lavalink image | The compose files replace its `ENTRYPOINT`, so compare the Java command and the user `lavalink` there with the ones of the image |
