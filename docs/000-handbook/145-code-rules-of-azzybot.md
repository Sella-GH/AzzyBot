---
title: Code rules of AzzyBot
type: rules
summary: The rules that only AzzyBot has, for its DSharpPlus packages, start and stop, commands, names that others depend on, stored values, the changelog and branches.
audience: [agent, human]
covers: [Directory.Packages.props, src/AzzyBot.Bot/Extensions/IServiceCollectionExtensions.cs, src/AzzyBot.Bot/Services/DiscordBotServiceHost.cs, src/AzzyBot.Bot/Utilities/JsonSourceGen.cs, src/AzzyBot.Bot/Utilities/AzzyHelp.cs, src/AzzyBot.Bot/Commands/Checks/**, src/AzzyBot.Bot/Settings/*.cs, src/AzzyBot.Data/Settings/DatabaseSettings.cs, scripts/New-ReleasePlan.ps1, .github/workflows/images.yml]
last_reviewed: 2026-12-27
status: current
---

# Code rules of AzzyBot

These rules apply to every change of the bot, next to the other pages of the handbook.
Where one of them differs from another page, it says which rule it changes and why.

## DSharpPlus

1. **All `DSharpPlus*` packages move to the same nightly version together,** in [Directory.Packages.props](../../Directory.Packages.props).
   The packages of one nightly are built from the same commit, so a mixed set can fail at run time.
2. **The DSharpPlus packages stay on nightly versions,** which changes the rule of the [working rules](010-working-rules.md#dependencies) to use the latest stable patch.
   Version 5.0, which the bot is written for, has no listed stable release (2026-12-27).
3. **No code, issue or pull request that an AI wrote goes to DSharpPlus,** because its [contributor guide](https://github.com/DSharpPlus/DSharpPlus/blob/master/CONTRIBUTING.md) refuses AI-generated code.
   Report a problem of DSharpPlus to the owner instead, who decides what goes there.

## Start and stop

1. **`StopAsync` of [DiscordBotServiceHost.cs](../../src/AzzyBot.Bot/Services/DiscordBotServiceHost.cs) never calls `DisconnectAsync`.**
   The host disposes the Discord client, which disconnects by itself and throws when somebody disconnected it before.
   That second disconnect crashed `docker stop`.

## Commands

1. **A new command group is registered by hand** in [IServiceCollectionExtensions.cs](../../src/AzzyBot.Bot/Extensions/IServiceCollectionExtensions.cs), because nothing searches for it.
   A group that is missing there never appears in Discord ([add a command](../300-guides/015-add-a-command.md)).
2. **A new or renamed command goes into every list that names commands.**
   The [context checks](../../src/AzzyBot.Bot/Commands/Checks) and the [help](../../src/AzzyBot.Bot/Utilities/AzzyHelp.cs) find a command by its name in text, so no build reports a missing one.
3. **[DebugCommands.cs](../../src/AzzyBot.Bot/Commands/DebugCommands.cs) compiles only in `Debug`.**
   Code elsewhere that uses it stands inside `#if DEBUG`, because `Release` removes the file.
4. **What differs in a container is decided at run time,** with `IsRunningInContainer` of [AzzyBotSettings](../../src/AzzyBot.Bot/Settings/AzzyBotSettings.cs) and never with a configuration of its own, so that every build compiles the same code.

## Names that others depend on

1. **The settings classes keep their names and the names of their properties.**
   The class names are the names of the sections of the configuration, so a rename breaks the settings file of every user.
2. **The entity classes keep their names,** because the model snapshot of the migrations names them.
3. **[legal/](../../legal), [LICENSE](../../LICENSE) and the file names of the [issue forms](../../.github/ISSUE_TEMPLATE) stay where they are.**
   Released bots link them by their address, and a released bot cannot be changed.

## Data

1. **A type that is read or written as JSON is listed in [JsonSourceGen.cs](../../src/AzzyBot.Bot/Utilities/JsonSourceGen.cs).**
   Serialisation by reflection is switched off, so a missing type fails only at run time.
2. **The address and the API keys of a user's AzuraCast instance are encrypted before they are stored,** with [Crypto](../../src/AzzyBot.Core/Utilities/Crypto.cs), and decrypted where they are used.
   They give access to the instance of somebody else.

## Projects and files

1. **A new project gets its own `COPY` line in all four Dockerfiles,** because the restore layer of each names the project files one by one.
   A pull request builds no image, so the mistake shows only when the images are built.
2. **The headings of the changelog have no brackets:** `## Unreleased` and `## <version> - <YYYY-MM-DD>`.
   This changes the form on the page [community files](090-community-files.md#the-changelog), because [New-ReleasePlan.ps1](../../scripts/New-ReleasePlan.ps1) reads the headings in this form.

## Branches

1. **A branch whose name starts with `dev/` publishes images on ghcr.io** when a push changes code or a Dockerfile ([the images](../500-operations/045-images.md)).
   Give other work another name, such as `<area>/<issue>-<short-name>`.
