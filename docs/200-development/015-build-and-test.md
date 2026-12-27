---
title: Build and test
type: reference
summary: The four build configurations and what each one changes, the commands that build the bot, what the tests cover and what to do when a build fails.
audience: [agent, human]
covers: [AzzyBot.slnx, Directory.Build.props, Directory.Packages.props, Shared.Build.*, .editorconfig, src/AzzyBot.Bot/AzzyBot.Bot.csproj, src/AzzyBot.Bot/Modules/Core/Files/AppStats.json, scripts/LocalCheckProject.psm1, scripts/Invoke-ScriptTest.ps1]
last_reviewed: 2026-12-27
status: current
---

# Build and test

Run every command from the root of the repository, after [the setup of the machine](005-setup.md).

## The configurations

The solution has four configurations.
Each one defines a constant of its own, which the code reads with `#if`.

| Configuration | Constant | Assembly | Optimised | Settings file in `Settings/` | Debug commands |
|---|---|---|---|---|---|
| `Debug` | `DEBUG` | `AzzyBot-Dev` | No | `AzzyBotSettings-Dev.json` | Yes |
| `Release` | `RELEASE` | `AzzyBot` | Yes | [AzzyBotSettings.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings.json) | No |
| `Docker` | `DOCKER` | `AzzyBot-Docker` | Yes | [AzzyBotSettings-Docker.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json) | No |
| `Docker-debug` | `DOCKER_DEBUG` | `AzzyBot-Docker-Dev` | No | `AzzyBotSettings-Dev.json` | Yes |

- Released images are built as `Docker`, and the images of `main` and of `dev/` branches as `Docker-debug` ([images](../500-operations/045-images.md)).
- A `Debug` build also runs most [jobs](../100-architecture/005-overview.md) every few minutes, so that a change of a job shows soon.
- Only a `Debug` build starts from a plain checkout.
  The other three read [AppStats.json](../../src/AzzyBot.Bot/Modules/Core/Files/AppStats.json), whose placeholders stop the bot until they are [replaced](005-setup.md#run-the-bot-in-docker).
- Because code under `#if` compiles in one configuration only, a change can build in one and fail in another.
  Build all four before a push.

## Build

```bash
dotnet restore AzzyBot.slnx --configfile Nuget.config
dotnet build AzzyBot.slnx -c Debug
```

The output lies in `artifacts/`, not in a `bin` folder beside each project.
The analysers of [Directory.Packages.props](../../Directory.Packages.props) and those in [src/CodeRules.Analyzers](../../src/CodeRules.Analyzers) run in every build.
The rules that the code does not follow yet are switched off at the end of [.editorconfig](../../.editorconfig), each with its count, and a change that corrects the code switches its rule on again.

[Shared.Build.props](../../Shared.Build.props) and [Shared.Build.targets](../../Shared.Build.targets) hold the general settings.
What only the bot needs is in [Directory.Build.props](../../Directory.Build.props), whose values win.

The [local check](../500-operations/030-local-check.md) restores and builds all four configurations, fails on every warning and runs the tests:

```bash
pwsh scripts/Invoke-LocalCheck.ps1 -Part build
```

One warning stays a warning: NU1900 says that nuget.org gave no list of known weaknesses, which says nothing about the code.
The [CodeQL](../500-operations/060-codeql.md) analysis is the part `codeql`, which runs only when you name it.

## Test

The bot has no unit tests, so prove a change of its behaviour with a run of the bot on your own server.

| What | Command |
|---|---|
| The analysers for the code rules | `dotnet test --solution AzzyBot.slnx -c Release` |
| The scripts of the repository, with [Pester](https://pester.dev/) | `pwsh scripts/Invoke-ScriptTest.ps1` |
| The Git hooks | `bash tests/githooks/test.sh` |

## When a build fails

| What you see | What to do |
|---|---|
| `NETSDK1045`, or a message that no SDK fits [global.json](../../global.json) | Install the SDK that `global.json` names. Never lower the version in the file to fit your machine |
| A restore that finds no package | Restore with `--configfile Nuget.config`, which holds the source |
| A warning that only one configuration shows | Look for `#if` around the reported line |
