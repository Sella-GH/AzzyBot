---
title: Code rules of AzzyBot
type: rules
summary: The rules that only AzzyBot has, for its DSharpPlus packages, AzuraCast, start and stop, commands, names that others depend on, stored values, the culture of texts, the changelog and branches.
audience: [agent, human]
covers: [Directory.Packages.props, src/AzzyBot.Core/Utilities/General/FileNameUtils.cs, src/AzzyBot.Bot/Extensions/General/IServiceCollectionExtensions.cs, src/AzzyBot.Bot/Services/Discord/DiscordBotServiceHost.cs, src/AzzyBot.Bot/Serialization/General/JsonSourceGen.cs, src/AzzyBot.Bot/Services/General/AzzyHelp.cs, src/AzzyBot.Bot/Checks/**, src/AzzyBot.Bot/Settings/*.cs, src/AzzyBot.Bot/Settings/*.json, src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml, src/AzzyBot.Data/Settings/DatabaseSettings.cs, src/AzzyBot.Core/Constants/CultureConstants.cs, ubuntu.Dockerfile, alpine.Dockerfile, scripts/New-ReleasePlan.ps1, .github/workflows/images.yml]
last_reviewed: 2026-12-28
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

## AzuraCast

1. **A coding agent opens no issue and no pull request at AzuraCast.**
   Its [policy on generative AI](https://github.com/AzuraCast/.github/blob/main/CONTRIBUTING.md#our-policy-on-generative-ai) expects a person who has reviewed every line and who says when AI helped.
   Report a problem of AzuraCast to the owner instead, who decides what goes there.
2. **What the server answers is read in its [source](https://github.com/AzuraCast/AzuraCast) before the bot relies on it,** because only the source shows every answer, also the one after a failure.
   The routes stand in `backend/config/routes/`, the answers in `backend/src/Controller/Api/` and the webhooks in `backend/src/Webhook/Connector/`.
   The pull request names the file, the line and the commit.
   For the name of an upload in [FileNameUtils.cs](../../src/AzzyBot.Core/Utilities/General/FileNameUtils.cs), the file is `backend/src/Flysystem/Normalizer/WhitespacePathNormalizer.php`.

## Start and stop

1. **`StopAsync` of [DiscordBotServiceHost.cs](../../src/AzzyBot.Bot/Services/Discord/DiscordBotServiceHost.cs) never calls `DisconnectAsync`.**
   The host disposes the Discord client, which disconnects by itself and throws when somebody disconnected it before.
   That second disconnect crashed `docker stop`.

## Commands

1. **A new command group is registered by hand** in [IServiceCollectionExtensions.cs](../../src/AzzyBot.Bot/Extensions/General/IServiceCollectionExtensions.cs), because nothing searches for it.
   A group that is missing there never appears in Discord ([add a command](../200-development/035-add-a-command.md)).
2. **A new or renamed command goes into every list that names commands.**
   The [context checks](../../src/AzzyBot.Bot/Checks) and the [help](../../src/AzzyBot.Bot/Services/General/AzzyHelp.cs) find a command by its name in text, so no build reports a missing one.
3. **[DebugGroup.cs](../../src/AzzyBot.Bot/Commands/General/DebugGroup.cs) compiles only in `Debug`.**
   Code elsewhere that uses it stands inside `#if DEBUG`, because `Release` removes the file.
4. **What differs in a container is decided at run time,** with `IsRunningInContainer` of [AzzyBotSettings](../../src/AzzyBot.Bot/Settings/AzzyBotSettings.cs) and never with a configuration of its own, so that every build compiles the same code.

## Names that others depend on

1. **The settings classes keep their names and the names of their properties.**
   The class names are the names of the sections of the configuration, so a rename breaks the settings file of every user.
2. **The entity classes keep their names and their namespace `AzzyBot.Data.Entities`,** because the model snapshot of the migrations names each by its full name.
   `Entities/` therefore has no area folders, which changes the rule for [folders and names](140-csharp-apps.md#folders-and-names).
3. **[legal/](../../legal), [LICENSE](../../LICENSE) and the file names of the [issue forms](../../.github/ISSUE_TEMPLATE) stay where they are.**
   Released bots link them by their address, and a released bot cannot be changed.

## Data

1. **A type that is read or written as JSON is listed in [JsonSourceGen.cs](../../src/AzzyBot.Bot/Serialization/General/JsonSourceGen.cs).**
   Serialisation by reflection is switched off, so a missing type fails only at run time.
2. **The address and the API keys of a user's AzuraCast instance are encrypted before they are stored,** with [Crypto](../../src/AzzyBot.Core/Services/General/Crypto.cs), and decrypted where they are used.
   They give access to the instance of somebody else.
3. **The default password of Lavalink stays in the settings templates [AzzyBotSettings.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings.json) and [AzzyBotSettings-Docker.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json),** and in [application.yml](../../src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml) of Lavalink.
   It is the one accepted exception to the rule against [secrets in code](080-security.md#secrets-and-identifiers), so a review does not report it.
   It is a well-known default for a server inside the network of the user, and [the settings guide](../300-guides/settings.md#music) says where to change it (`LavalinkPassword`).

## Culture

1. **Text for people is formatted with [`CultureConstants.UserText`](../../src/AzzyBot.Core/Constants/CultureConstants.cs), which is British English.**
   [Program.cs](../../src/AzzyBot.Bot/Program.cs) also sets it once as the culture of every thread, so a text without a named culture looks the same.
   This changes the rule for [invariant data and texts](120-csharp-json-aot-and-analysers.md#native-aot-and-trimming) to follow `CultureInfo.CurrentCulture` as the region of the user and never to set it.
   The bot runs on a server, whose region says nothing about the person who reads the answer in Discord, and the same date would otherwise look different on every server.
2. **Data for programs is formatted with `CultureInfo.InvariantCulture`, and its dates follow ISO 8601.**
   Name the culture each time, because the default is the one for people.
   Such data is a stored value, an address, a file name or the time of a log line.
   A file name writes a time as `HH-mm-ss`, because Windows allows no colon there.

## Projects and files

1. **A project stands in `src/<name>/`, or both Dockerfiles get a pattern for it.**
   The `COPY` line before the restore takes the project files and each [Directory.Build.props](../../src/CodeRules.Analyzers/Directory.Build.props) one folder below [src/](../../src), and the build files in the root of the repository.
   A project in a deeper folder needs a pattern of its own there, and so does another kind of file that the restore reads.
   A pull request builds no image, so the mistake shows only when the images are built.
2. **The headings of the changelog have no brackets:** `## Unreleased` and `## <version> - <YYYY-MM-DD>`.
   This changes the form on the page [community files](090-community-files.md#the-changelog), because [New-ReleasePlan.ps1](../../scripts/New-ReleasePlan.ps1) reads the headings in this form.

## Branches

1. **A branch whose name starts with `dev/` publishes images on ghcr.io** when a push changes code or a Dockerfile ([the images](../500-operations/045-images.md)).
   Give other work another name, such as `<area>/<issue>-<short-name>`.
