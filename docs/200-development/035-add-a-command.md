---
title: Add a command
type: guide
summary: Add a slash command to a group of the bot with its checks and texts, register a new group and bring the lists that name commands up to date.
audience: [agent, human]
covers: [src/AzzyBot.Bot/Commands/**, src/AzzyBot.Bot/Checks/**, src/AzzyBot.Bot/Choices/**, src/AzzyBot.Bot/Autocompletes/**, src/AzzyBot.Bot/Services/General/AzzyHelp.cs, src/AzzyBot.Bot/Services/AzuraCast/AzuraCastAccess.cs, src/AzzyBot.Bot/Services/AzuraCast/*AzuraCastLookupService.cs, src/AzzyBot.Bot/Extensions/General/IServiceCollectionExtensions.cs, src/AzzyBot.Bot/Services/Discord/DiscordBotService.cs]
last_reviewed: 2026-12-28
status: current
---

# Add a command

Follow this guide to add a slash command, in a group that exists or in a new one.
The bot builds its commands with [DSharpPlus.Commands](https://dsharpplus.github.io/DSharpPlus/).

## Before you start

- [Set up your machine](../200-development/005-setup.md), so that you can try the command on your own server.
- Read [the rules for commands](../000-handbook/145-code-rules-of-azzybot.md#commands) and [the list of the groups](../100-architecture/005-overview.md).

## Steps

### Write the method

Each group is a class in a file of its own in a folder of its area in [src/AzzyBot.Bot/Commands](../../src/AzzyBot.Bot/Commands), and a class nested in a group becomes a sub-group of it.
A method of a group becomes a subcommand, and its parameters become the options:

```csharp
[Command("ping"), Description("Answers with a short sign of life.")]
public ValueTask PingAsync(SlashCommandContext context)
{
    ArgumentNullException.ThrowIfNull(context);

    return PingCoreAsync(context);
}

private async ValueTask PingCoreAsync(SlashCommandContext context)
{
    _logger.CommandRequested(nameof(PingAsync), context.User.Username);

    await context.EditResponseAsync("Pong!");
}
```

- Check the arguments in the method that carries the attributes and put the work into the private `Core` method below it ([asynchronous C# code](../000-handbook/250-csharp-async.md#waiting-for-a-task)).
- A command of a group with `[RequireGuild]` checks `context.Guild` with `ArgumentNullException.ThrowIfNull(context.Guild, nameof(context))` and hands the guild to the `Core` method.
- Give the command and every parameter a `Description`, because the help command leaves out a command without one.
- A custom check of the command or its group has already deferred the answer, so edit it.
  Without such a check, or with `DiscordAdministratorCheck(DefersAnswer = false)`, call `context.DeferResponseAsync()` first.
- Offer fixed values with a class in [Choices](../../src/AzzyBot.Bot/Choices) and values that depend on the server with one in [Autocompletes](../../src/AzzyBot.Bot/Autocompletes).
- Put a text that several places use into [GeneralTextConstants](../../src/AzzyBot.Bot/Constants/GeneralTextConstants.cs).
- Refuse `@everyone` where a command stores a role, because Discord does not list it among the roles of a member, so it opens nothing.
- Give an option that holds a secret, such as a key or the address of an instance, `SecretOption`, so that the error report only says that it was set and the answer to a refused or failed command is private.
- Name the parameter of an AzuraCast station `station`, because the checks read it by that name with `ReadStationOption` of [CommandContextExtensions](../../src/AzzyBot.Bot/Extensions/AzuraCast/CommandContextExtensions.cs).
  It returns `null` when the command names no station.

### Read the station

A command of a station takes the instance and the station from [IAzuraCastLookupService](../../src/AzzyBot.Bot/Services/AzuraCast/IAzuraCastLookupService.cs), so that every command logs and answers a missing one in the same way:

```csharp
AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guildId, AzuraCastIncludes.Stations);
if (azuraCast is null)
    return;

AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guildId, azuraCast, station);
if (azuraCastStation is null)
    return;

AzuraCastAccess access = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);
```

- Name in the [includes](../../src/AzzyBot.Data/Enums/General/AzuraCastIncludes.cs) only what the command reads besides the instance.
- Ask [AzuraCastAccess](../../src/AzzyBot.Bot/Services/AzuraCast/AzuraCastAccess.cs) for the address and the key of a request: `ForStation` for a request about a station and `ForInstance` for one that needs the administrator key.
  It decrypts them, so call it only where a request needs them.
- A read or an upload through [IAzuraCastApiService](../../src/AzzyBot.Bot/Services/AzuraCast/IAzuraCastApiService.cs) gives `null` when AzuraCast refuses the key, so only `null` is a missing permission.
  After another error such as 404, 413 or 429 it throws an [AzuraCastRequestException](../../src/AzzyBot.Bot/Services/AzuraCast/AzuraCastRequestException.cs).
  A command leaves it alone, because [DiscordCommandsErrorHandler](../../src/AzzyBot.Bot/Services/Discord/DiscordCommandsErrorHandler.cs) answers the user, and an autocomplete catches it and sends the text to the notification channel.
  The reads that only add a detail or ask whether something is online pass `isRequired: false` in [AzuraCastApiService](../../src/AzzyBot.Bot/Services/AzuraCast/AzuraCastApiService.cs) and also give `null` then.
- An autocomplete cannot answer with a message, so it reads through [AzuraCastAutocompleteLookup](../../src/AzzyBot.Bot/Autocompletes/AzuraCast/AzuraCastAutocompleteLookup.cs), which only logs what is missing.
- A file goes to the user through [FileAnswer](../../src/AzzyBot.Bot/Services/Discord/FileAnswer.cs), which says so when the file is too big for Discord and deletes it afterwards.
  Give it a temporary file and never one that the bot still needs.
- A suggestion whose name comes from outside the bot, such as a song or a playlist, is made with [AutocompleteChoices](../../src/AzzyBot.Bot/Autocompletes/AutocompleteChoices.cs), because Discord accepts no empty name and none over 100 characters.
  The value is a number when the option takes one.
- An autocomplete of a command with `AzuraCastDiscordPermissionCheck` suggests only to a member who may run the command, so it asks `IsAllowedAsync` of that lookup before it reads anything.
  The one that offers the stations keeps only those of `FindAllowedStations` of the same lookup, before it asks AzuraCast.

### Add the checks

A check is an attribute on the method or on the group.
The user permissions of `RequirePermissions` only set who sees a slash command at first, so a command for administrators also needs a check that looks at the user when it runs: `DiscordAdministratorCheck`, `AzuraCastDiscordPermissionCheck`, `StationRoleOrAdministratorCheck` or `RequireApplicationOwner`.
Every command of `azuracast`, `config` and `dj` needs one of them, because a server that opens such a group to a role in Discord opens all its commands.
The custom ones are in [Checks](../../src/AzzyBot.Bot/Checks):

| Attribute | What it refuses | A list that names commands |
|---|---|---|
| `DiscordAdministratorCheck` | A member without the Discord permission Administrator on the server | No |
| `DiscordAttachFilesCheck` | A member without the Discord permission Attach Files in the channel of the command | No |
| `ModuleActivatedCheck` | A server without accepted legal terms, or without AzuraCast set up. It checks every module that the attribute names in their order, and the first one that fails gives the answer | No |
| `AzuraCastOnlineCheck` | An instance that is offline. When its status check is off, the check asks the instance first whether it is back | No |
| `AzuraCastDiscordPermissionCheck` | A member with none of the roles that the attribute names. The role of a station counts only for the station in the option `station`, so without that option only the instance admins pass. A station that is not stored is refused, except where only the instance admins may run the command | No |
| `StationRoleOrAdministratorCheck` | A member who is neither an administrator of the server nor an instance admin nor an admin or a DJ of any of its stations. It is for a command that names no station and also works without AzuraCast | No |
| `AzuraCastDiscordChannelCheck` | A command outside the channel of the station | The switch over the command names |
| `AzuraCastFeatureCheck` | A feature that the station has not switched on | No |

- Where a list names commands, add yours with its group, such as `dj skip-song`.
- A check refuses by returning a text.
  One that throws also stops the command but gives no reason, so the bot reports its exception.
- A new check needs an attribute class, its registration with `AddCheck` in [IServiceCollectionExtensions](../../src/AzzyBot.Bot/Extensions/General/IServiceCollectionExtensions.cs) and an answer in `RespondToChecksExceptionAsync` of [DiscordBotService](../../src/AzzyBot.Bot/Services/Discord/DiscordBotService.cs).

### Register a new group

A subcommand of an existing group needs nothing here.
A new group needs two entries by hand:

1. `extension.AddCommand(typeof(...))` in `IServiceCollectionExtensions`, with `settings.ServerId` as the second argument when only the home server gets it.
2. A case with its name in `CheckIfMemberHasPermission` of [AzzyHelp](../../src/AzzyBot.Bot/Services/General/AzzyHelp.cs), or the help command hides the group.

### Tell the users

Add the command under `## Unreleased` in [CHANGELOG.md](../../CHANGELOG.md), and to the features in [README.md](../../README.md) when it adds one.
Add it to [Commands](../300-guides/commands.md) too, which tells users what each command does and who may run it.

## Check the result

Build both [configurations](../200-development/015-build-and-test.md#the-configurations), then start the bot and try the command on your server:

```bash
cd src/AzzyBot.Bot
dotnet run
```

The command appears when you type `/`, `/core help` describes it, and a member without the permission gets the answer of the check.

## Related

- [Change the database](025-change-the-database.md), when the command stores something.
