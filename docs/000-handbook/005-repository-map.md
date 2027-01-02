---
title: Repository map
type: reference
summary: What each folder and key file of AzzyBot holds, what to read for the tasks that only this project has, and which file or document owns each fact of the project.
audience: [agent, human]
covers: [AzzyBot.slnx]
last_reviewed: 2026-12-28
status: current
---

# Repository map

This page lists what the folders of this repository hold and where the facts of the project live, and it completes the [handbook overview](000-overview.md).

## What the repository holds

| Path | What it is |
|---|---|
| [src/AzzyBot.Bot/](../../src/AzzyBot.Bot) | The program: the Discord commands, the services, the scheduled jobs and the settings |
| [src/AzzyBot.Core/](../../src/AzzyBot.Core) | What the other projects share: encryption, logging, files and system statistics |
| [src/AzzyBot.Data/](../../src/AzzyBot.Data) | The database: the entities, the migrations and the access to them |
| [src/CodeRules.Analyzers/](../../src/CodeRules.Analyzers) | Analysers for the code rules of the handbook |
| [src/SharedCode/](../../src/SharedCode) | [Ready-made sources](540-ready-made-sources.md), which the projects compile in and nobody edits here |
| [tests/AzzyBot.Bot.Tests/](../../tests/AzzyBot.Bot.Tests), [tests/AzzyBot.Core.Tests/](../../tests/AzzyBot.Core.Tests) and [tests/AzzyBot.Data.Tests/](../../tests/AzzyBot.Data.Tests) | The unit tests of the program, of what the projects share and of the database code |
| [tests/scripts/](../../tests/scripts) and [tests/githooks/](../../tests/githooks) | The tests of the scripts and of the Git hooks |
| [docs/](../README.md) | The documentation |
| [docs/site/](../site) | The settings, the menu and the home page of the [documentation site](../500-operations/180-documentation-site.md) |
| [legal/](../../legal) | The privacy policy and the terms of service of the hosted bot |
| [scripts/](../../scripts) | The [local check](../500-operations/030-local-check.md), the checks of the texts and the plan of a release |
| [.github/](../../.github) | The workflows, their actions, the settings of Dependabot and the templates |
| [.githooks/](../../.githooks) | The [Git hooks](../500-operations/050-hooks.md) |
| [.agents/skills/](../../.agents/skills/README.md) | The skills for coding agents |
| [.vscode/](../../.vscode) | The build task and the debug configuration of VS Code |

## Key files

| File | What it is |
|---|---|
| [AzzyBot.slnx](../../AzzyBot.slnx) | The solution, with the build configurations `Debug` and `Release` |
| [dotnet-tools.json](../../.config/dotnet-tools.json) | The [local tools](https://learn.microsoft.com/dotnet/core/tools/local-tools-how-to-use) with their versions, which `dotnet tool restore` installs |
| [Program.cs](../../src/AzzyBot.Bot/Program.cs) | The entry point and the order of the start |
| [IServiceCollectionExtensions.cs](../../src/AzzyBot.Bot/Extensions/General/IServiceCollectionExtensions.cs) | The registration of the services, the commands, the checks, the jobs and Lavalink |
| [Commands/](../../src/AzzyBot.Bot/Commands) | The slash commands |
| [Checks/](../../src/AzzyBot.Bot/Checks), [Choices/](../../src/AzzyBot.Bot/Choices) and [Autocompletes/](../../src/AzzyBot.Bot/Autocompletes) | The checks, fixed values and autocompletion of the commands |
| [CronJobs/](../../src/AzzyBot.Bot/CronJobs) | The scheduled jobs |
| [AzzyBotSettings.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings.json) | The settings file of a `Release` build outside a container, without values for the secrets |
| [AzzyBotSettings-Docker.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json) | The settings file of a `Release` build in a container, which the release archive ships |
| [application.yml](../../src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml) | The configuration of Lavalink |
| [DbActions.cs](../../src/AzzyBot.Data/Services/General/DbActions.cs) | The reads and writes of the database |
| [Migrations/](../../src/AzzyBot.Data/Migrations) | The migrations and the model snapshot of Entity Framework Core |
| [docker-compose.yml](../../docker-compose.yml) | How a user runs the released bot with its database and Lavalink |
| [docker-compose.dev.yml](../../docker-compose.dev.yml) | What differs for the `dev` image of `main`, given to `docker compose` after `docker-compose.yml`, each with `-f` |
| [ubuntu.Dockerfile](../../ubuntu.Dockerfile) and [alpine.Dockerfile](../../alpine.Dockerfile) | The two variants of the [images](../500-operations/045-images.md) |

## What to read for the tasks of this project

| Task | Read |
|---|---|
| Understand how the bot works | [Architecture overview](../100-architecture/005-overview.md) |
| Set up a machine, build and test | [Set up](../200-development/005-setup.md) and [build and test](../200-development/015-build-and-test.md) |
| Change code of the bot | [Code rules of AzzyBot](145-code-rules-of-azzybot.md) |
| Change the database | [Change the database](../200-development/025-change-the-database.md) |
| Add a command | [Add a command](../200-development/035-add-a-command.md) |
| Change a workflow, the local check or a release | [CI and the workflows](../500-operations/005-ci.md), [releases](../500-operations/025-releases.md) and [the images](../500-operations/045-images.md) |
| Review a new version of a dependency | [Review a dependency bump](../500-operations/035-review-a-dependency-bump.md) |
| Label an issue or a pull request | [Labels of AzzyBot](../500-operations/055-labels.md) |

## Where the facts of this project live

| Fact | Home |
|---|---|
| The version and how it is chosen | [The version scheme](../500-operations/025-releases.md#the-version-scheme) |
| Versions of the dependencies | [Directory.Packages.props](../../Directory.Packages.props), [Shared.Packages.props](../../Shared.Packages.props) for the analysers and most test packages, [global.json](../../global.json) and [what moves together](../400-reference/055-dependency-review.md#placement) |
| Build settings | [Directory.Build.props](../../Directory.Build.props) for what only the bot needs, [Shared.Build.props](../../Shared.Build.props) and [Shared.Build.targets](../../Shared.Build.targets) for the rest |
| Code style and severities | [.editorconfig](../../.editorconfig) |
| Settings of the bot and their defaults | [AzzyBotSettings.cs](../../src/AzzyBot.Bot/Settings/AzzyBotSettings.cs) and [DatabaseSettings.cs](../../src/AzzyBot.Data/Settings/DatabaseSettings.cs) |
| Addresses that the bot shows | [UriStrings.resx](../../src/AzzyBot.Bot/Resources/UriStrings.resx) |
| How a user installs and uses the bot | The guides in [docs/300-guides](../300-guides), published at <https://azzybot.github.sellara.dev> |
