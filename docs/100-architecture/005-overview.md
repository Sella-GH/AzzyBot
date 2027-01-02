---
title: Architecture overview
type: architecture
summary: The three projects of AzzyBot, how it starts, its services, commands, database, music through Lavalink, encrypted values, scheduled jobs and the reasons for runtime choices.
audience: [agent, human]
covers: [src/AzzyBot.Bot/Program.cs, src/AzzyBot.Bot/Extensions/**, src/AzzyBot.Bot/Services/**, src/AzzyBot.Bot/CronJobs/**, src/AzzyBot.Core/Services/General/Crypto.cs, src/AzzyBot.Data/Extensions/**, src/AzzyBot.Data/Services/**, src/AzzyBot.Data/AzzyDbContext.cs, Directory.Build.props, Shared.Build.*]
last_reviewed: 2026-12-28
status: current
---

# Architecture overview

AzzyBot is one program that connects to Discord, answers slash commands, watches AzuraCast instances and plays music in voice channels through Lavalink.

## Parts

| Project | Job | Uses |
|---|---|---|
| [AzzyBot.Bot](../../src/AzzyBot.Bot) | The program with its commands, services, jobs and settings | Core and Data |
| [AzzyBot.Core](../../src/AzzyBot.Core) | [Encryption](../../src/AzzyBot.Core/Services/General/Crypto.cs), [logging](../../src/AzzyBot.Core/Extensions/General/ILoggingBuilderExtensions.cs), files and system statistics | Nothing of the others |
| [AzzyBot.Data](../../src/AzzyBot.Data) | Entities, migrations and database access with Entity Framework Core | Core |

`AzzyBot.Core` also compiles the [ready-made sources](../000-handbook/540-ready-made-sources.md) of the folders `Logging` and `Network` in [src/SharedCode/](../../src/SharedCode), whose types `AzzyBot.Bot` sees too.

Outside the program there are Discord, a PostgreSQL database, a Lavalink server and the AzuraCast instances of the servers that use the bot.
The bot reads the releases of its own repository on GitHub to announce a newer version.

## How it starts

[Program.cs](../../src/AzzyBot.Bot/Program.cs) does these steps in this order:

1. It looks whether it runs in a container, which the images of .NET say with the variable `DOTNET_RUNNING_IN_CONTAINER`, and reads the log level.
   In a container the variables `LOG_LEVEL` and `LOG_RETENTION_DAYS` count, and elsewhere the argument `-LogLevel=<level>`.
2. In a container it waits 30 seconds for the database, unless `SKIP_WAITING` is `true`.
3. It builds an empty host whose content root is the folder of the program, and adds the logging to the console and to a file for each day in `Logs/`.
   A file of 9 MB goes on in a further one of the same day, and after 30 files of a day the oldest one makes room.
   It stays below the largest file that the bot sends to Discord, so `/admin view-logs` can send each of them.
4. It reads the settings file of the configuration from `Settings/` ([the configurations](../200-development/015-build-and-test.md#the-configurations)).
   `Settings/`, `Logs/` and `Certificates/` lie below the content root, so the folder from which somebody starts the bot does not matter.
5. It registers the services and validates every section of the settings.
   An invalid section ends the program with its message.
6. It applies the pending migrations, and it waits for as long as the database does not answer.
7. It starts the jobs that run at start, then the hosted services.

The first hosted service, [CoreServiceHost](../../src/AzzyBot.Bot/Services/General/CoreServiceHost.cs), creates the row of the bot in the database and changes the encryption key when a new one is set.
[DiscordBotServiceHost](../../src/AzzyBot.Bot/Services/Discord/DiscordBotServiceHost.cs) then connects to Discord with the status of the settings and logs the address that invites the bot.

The bot has one home server, the one of the setting `ServerId`, and it ends itself when it is not a member of it ([DiscordGuildsHandler](../../src/AzzyBot.Bot/Services/Discord/DiscordGuildsHandler.cs)).

## Services

The services are singletons, registered in [IServiceCollectionExtensions.cs](../../src/AzzyBot.Bot/Extensions/General/IServiceCollectionExtensions.cs).
A method that reaches the database, the network or a file takes a `CancellationToken` as its last parameter.
Jobs pass theirs on, while commands, autocompletes, checks and event handlers call without one, because DSharpPlus gives them none.

| Service | Job |
|---|---|
| [DiscordBotService](../../src/AzzyBot.Bot/Services/Discord/DiscordBotService.cs) | Sends messages, checks channel permissions and reports errors to the error channel |
| [WebRequestService](../../src/AzzyBot.Bot/Services/General/WebRequestService.cs) | Every HTTP request, with one named client and retries |
| [PrivateHostGuard](../../src/AzzyBot.Bot/Services/General/PrivateHostGuard.cs) | Refuses a connection to an address that is not public, unless the setting `AllowedPrivateHosts` lists the host |
| [UpdaterService](../../src/AzzyBot.Bot/Services/General/UpdaterService.cs) | Looks for a newer release of the bot |
| [CoreService](../../src/AzzyBot.Bot/Services/General/CoreService.cs) | Reminds and then removes servers that do not use the bot |
| [AzuraCastApiService](../../src/AzzyBot.Bot/Services/AzuraCast/AzuraCastApiService.cs) | The calls of the AzuraCast API |
| [AzuraCastFileService](../../src/AzzyBot.Bot/Services/AzuraCast/AzuraCastFileService.cs) | Finds added and removed files of a station |
| [AzuraCastPingService](../../src/AzzyBot.Bot/Services/AzuraCast/AzuraCastPingService.cs) | Finds out whether an instance is online |
| [AzuraCastUpdateService](../../src/AzzyBot.Bot/Services/AzuraCast/AzuraCastUpdateService.cs) | Looks for updates of an instance |
| [MusicStreamingService](../../src/AzzyBot.Bot/Services/MusicStreaming/MusicStreamingService.cs) | The player of a server |
| [CronJobManager](../../src/AzzyBot.Bot/Services/General/CronJobManager.cs) | Starts a job at once and takes the exceptions of the jobs |

The bot asks Discord for the intents of servers and of voice states only.

## Commands

The bot has slash commands only, made with DSharpPlus.Commands, and their names are written with hyphens (kebab case).

| Group | Class | Where it is registered |
|---|---|---|
| `admin` | [AdminGroup](../../src/AzzyBot.Bot/Commands/General/AdminGroup.cs) | The home server only |
| `azuracast`, `dj`, `music` | [AzuraCastGroup](../../src/AzzyBot.Bot/Commands/AzuraCast/AzuraCastGroup.cs), [DjGroup](../../src/AzzyBot.Bot/Commands/AzuraCast/DjGroup.cs), [MusicGroup](../../src/AzzyBot.Bot/Commands/AzuraCast/MusicGroup.cs) | Every server |
| `config`, `legals` | [ConfigGroup](../../src/AzzyBot.Bot/Commands/General/ConfigGroup.cs), [LegalsGroup](../../src/AzzyBot.Bot/Commands/General/LegalsGroup.cs) | Every server |
| `core` | [CoreGroup](../../src/AzzyBot.Bot/Commands/General/CoreGroup.cs) | Every server |
| `player` | [PlayerGroup](../../src/AzzyBot.Bot/Commands/MusicStreaming/PlayerGroup.cs) | Every server |
| `debug` | [DebugGroup](../../src/AzzyBot.Bot/Commands/General/DebugGroup.cs) | The home server, in `Debug` |

Before a command runs, its [context checks](../../src/AzzyBot.Bot/Checks) decide whether it may, for example whether the legal terms are accepted, the AzuraCast instance is online, the user has the role and the channel is the right one.
The bot stores whether an instance is online, and [AzuraStatusPingJob](../../src/AzzyBot.Bot/CronJobs/AzuraCast/AzuraStatusPingJob.cs) brings that up to date every 15 minutes.
When the status check of an instance is off, the job and the context check ask the instance only while it counts as offline, and a switch for each of the two turns that off.
A failed check or an exception goes to [DiscordCommandsErrorHandler](../../src/AzzyBot.Bot/Services/Discord/DiscordCommandsErrorHandler.cs), which answers the user or reports the error.

## Database

PostgreSQL holds what each server has set up.
[AzzyDbContext](../../src/AzzyBot.Data/AzzyDbContext.cs) comes from a pooled factory, and the commands and jobs read and write through [DbActions](../../src/AzzyBot.Data/Services/General/DbActions.cs).

| Entity | Holds |
|---|---|
| `GuildEntity` and its preferences | A server, the acceptance of the legal terms and its general settings |
| `AzuraCastEntity`, its checks and preferences | The AzuraCast instance of a server |
| `AzuraCastStationEntity`, its checks, preferences and requests | A station of an instance |
| `MusicStreamingEntity` | The volume and the now playing message of the player |
| `AzzyBotEntity` | When the bot last cleaned up, reminded and looked for updates |

Unique indexes keep one row for each server and one for each station number within an instance.
A method that creates such a row treats the refusal of the database as a row that exists already.

The connection settings are in the section `DatabaseSettings`, with an optional TLS connection and an optional server version.
`UseSsl` switches the TLS settings on, and `SslMode` is `Prefer` by default.
This mode connects without encryption when the server offers none and never checks the certificate, so it fits a database on the same machine.
`Require` or `VerifyFull` fit every other one.
The bot switches off the other encryption that the driver knows, the one of Kerberos (GSSAPI), because no setting offers Kerberos and its library in the Alpine image crashes when two connections open at the same time.
[Change the database](../200-development/025-change-the-database.md) says how the schema changes.

## Music through Lavalink

The bot sends no audio itself.
[Lavalink4NET](https://github.com/angelobreuer/Lavalink4NET) tells a [Lavalink](https://github.com/lavalink-devs/Lavalink) server what to play, and that server streams into the voice channel.
The address and the password come from `MusicStreamingSettings`.
Without an address the bot takes port 2333, in a container on the host `AzzyBot-Ms`, which is the name in the compose files, and elsewhere on `localhost`.
The connection uses HTTP, and HTTPS when `LavalinkUseTls` is set.
The shipped [application.yml](../../src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml) switches on the HTTP source, which plays the mount points of a station, and SoundCloud, which `player play` offers, and leaves the other built-in sources off.

Two checks keep Lavalink to public addresses:

- The bot checks the address of a link with `PrivateHostGuard` and gives Lavalink the address that it checked, not the text of the user ([TrackLink](../../src/AzzyBot.Bot/Services/MusicStreaming/TrackLink.cs)).
- The compose files block the internal networks in the container of Lavalink.
  The container sets these routes as root at its start and then runs Lavalink as a user without rights.
  `ALLOWED_PRIVATE_ADDRESSES` lists the exceptions.

## Encryption of stored values

These values are encrypted with AES-GCM and a 256-bit key before they are stored:

- the address of an AzuraCast instance
- the administrative API key of an instance
- the API key of a station

The key is the setting `EncryptionKey`, which has 32 ASCII characters.
The bot clears its copies of the key as bytes when it no longer needs them, but the text in the settings cannot be cleared and stays in memory until the process ends.
When `NewEncryptionKey` is set, the bot encrypts the stored values again at its next start and writes the new key into its settings file.

## Scheduled jobs

[NCronJob](https://github.com/NCronJob-Dev/NCronJob) runs the jobs of [CronJobs/](../../src/AzzyBot.Bot/CronJobs).
A `Debug` build runs them every few minutes, so their effect shows while you work on them.

At a shutdown NCronJob cancels the token of the running jobs, and the host waits for them as long as its shutdown timeout allows.
A step that must not be cut off from the one before it, such as the record of a message that was sent, gets `CancellationToken.None` and a comment that says why.
A song request that still waits for its turn is held in memory only and ends with the process.

| Job | Runs | Also at start or on demand |
|---|---|---|
| `AzuraPersistentNowPlayingJob`, `MusicStreamingPersistentNowPlayingJob` | Every minute | |
| `AzuraStatusPingJob` | Every 15 minutes | On demand |
| `AzuraCheckFileChangesJob` | Every hour | On demand |
| `AzuraCheckUpdatesJob`, `AzzyBotUpdateCheckJob` | Every 6 hours | The first on demand |
| `AzuraCheckApiPermissionsJob`, `AzzyBotCheckPermissionsJob` | Every 12 hours | On demand |
| `AzzyBotInactiveGuildJob`, `DatabaseCleaningJob`, `LogfileCleaningJob` | Every day | The first on demand, the others at start |
| `AzuraRequestJob` | Never on its own | For each song request |

## Runtime choices

The settings are in [Directory.Build.props](../../Directory.Build.props), [Shared.Build.props](../../Shared.Build.props), [Shared.Build.targets](../../Shared.Build.targets), the project files and the Dockerfiles.

| Choice | Reason |
|---|---|
| Runtime async (`runtime-async=on`) | The runtime of .NET 11 handles async methods itself, without a state machine of the compiler |
| Server garbage collection | The bot runs as a service that serves many servers at once |
| Globalisation is not invariant | Cultures stay available, so the images hold ICU and set the locale |
| JSON with source generators, reflection off | The types that are serialised are known at build time |
| Configuration binding with a source generator | The settings are bound by generated code instead of reflection |
| Every request asks for HTTP/2 or lower | HTTP/3 opens its connections without the check of the address. The images still hold `libmsquic`, the library of HTTP/3 |
| Overflow checks | An integer overflow throws instead of giving a wrong value |

## Constraints

- The names of the settings classes and of the entity classes stay ([names that others depend on](../000-handbook/145-code-rules-of-azzybot.md#names-that-others-depend-on)).
- `StopAsync` does not disconnect the Discord client ([start and stop](../000-handbook/145-code-rules-of-azzybot.md#start-and-stop)).

## Related

- [Set up](../200-development/005-setup.md)
- [Add a command](../200-development/035-add-a-command.md)
- [Change the database](../200-development/025-change-the-database.md)
