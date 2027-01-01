---
title: Build and test
type: reference
summary: The two build configurations and what each one changes, the commands that build the bot, what the tests cover and what to do when a build fails.
audience: [agent, human]
covers: [AzzyBot.slnx, tests/AzzyBot.*/**, Directory.Build.props, Directory.Packages.props, Shared.Build.*, .editorconfig, src/AzzyBot.Bot/AzzyBot.Bot.csproj, scripts/LocalCheckProject.psm1, scripts/Invoke-ScriptTest.ps1]
last_reviewed: 2026-12-28
status: current
---

# Build and test

Run every command from the root of the repository, after [the setup of the machine](005-setup.md).

## The configurations

The solution has the configurations `Debug` and `Release`, and the program is called `AzzyBot` in both.

| What | `Debug` | `Release` |
|---|---|---|
| Optimised | No | Yes |
| Settings file in `Settings/` | `AzzyBotSettings-Dev.json` | [AzzyBotSettings.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings.json), and in a container [AzzyBotSettings-Docker.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json) |
| Name that the bot shows | `AzzyBot-Dev` | `AzzyBot` |
| Debug commands | Yes | No |
| Most [jobs](../100-architecture/005-overview.md) outside a container | Every few minutes, so that a change of a job shows soon | On their real schedule |

- Released images are built as `Release`, and the images of `main` and of `dev/` branches as `Debug` ([images](../500-operations/045-images.md)).
- Whether the bot runs in a container is no matter of the build, because it [finds that out when it starts](../100-architecture/005-overview.md#how-it-starts).
- Code under `#if DEBUG` compiles in one configuration only, so a change can build in one and fail in the other.
  Build both before a push.
- The build writes the file `AppStats.json` with the commit and its date, which the bot shows.
  Only the image workflow counts the lines of code, so another build shows 0.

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

The [local check](../500-operations/030-local-check.md) restores and builds both configurations, fails on every warning and runs the tests.
It also fails when the model of the database has a change without a [migration](025-change-the-database.md):

```bash
pwsh scripts/Invoke-LocalCheck.ps1 -Part build
```

One warning stays a warning: NU1900 says that nuget.org gave no list of known weaknesses, which says nothing about the code.
The [CodeQL](../500-operations/060-codeql.md) analysis is the part `codeql`, which runs only when you name it.

## Test

The unit tests are in [tests/AzzyBot.Bot.Tests](../../tests/AzzyBot.Bot.Tests), [tests/AzzyBot.Core.Tests](../../tests/AzzyBot.Core.Tests) and [tests/AzzyBot.Data.Tests](../../tests/AzzyBot.Data.Tests), and they need no database, no Discord and no AzuraCast.
Prove a change of what the bot does with one of those with a run of the bot on your own server.
The `dotnet test` commands read the build of the same configuration.

| What | Command |
|---|---|
| Every unit test and the tests of the analysers for the code rules | `dotnet test --solution AzzyBot.slnx -c Release` |
| The unit tests of one project | `dotnet test --project tests/AzzyBot.Bot.Tests -c Release` |
| The scripts of the repository, with [Pester](https://pester.dev/) | `pwsh scripts/Invoke-ScriptTest.ps1` |
| The Git hooks | `bash tests/githooks/test.sh` |

[SonarQube Cloud](../500-operations/005-ci.md) measures which lines of the bot the unit tests and the [tests with the stand-in](#commands-against-a-stand-in-for-discord) run.

### Commands against a stand-in for Discord

[tests/AzzyBot.Bot.IntegrationTests](../../tests/AzzyBot.Bot.IntegrationTests) starts the whole bot with a stand-in for Discord and for AzuraCast, sends it slash commands, clicks on buttons and half-typed options, and reads its answers.
No request leaves the computer, and the tests write their own settings, so they need no token.
They need a PostgreSQL server on which they may create a database, and they fail without one.
The [pull request check](../500-operations/005-ci.md#the-gate-of-main) runs them on GitHub with a server of its own.
The project is not in [AzzyBot.slnx](../../AzzyBot.slnx), because the tests of the solution need no server, so name it in the command:

```bash
docker run -d --rm --name azzybot-test-database -e POSTGRES_PASSWORD=test -p 127.0.0.1:55432:5432 postgres:17-alpine
export AZZYBOT_TEST_DATABASE='Host=localhost;Port=55432;Username=postgres;Password=test'
dotnet test --project tests/AzzyBot.Bot.IntegrationTests -c Debug
docker stop azzybot-test-database
```

## When a build fails

| What you see | What to do |
|---|---|
| `NETSDK1045`, or a message that no SDK fits [global.json](../../global.json) | Install the SDK that `global.json` names. Never lower the version in the file to fit your machine |
| A restore that finds no package | Restore with `--configfile Nuget.config`, which holds the source |
| A warning that only one configuration shows | Look for `#if DEBUG` around the reported line |
