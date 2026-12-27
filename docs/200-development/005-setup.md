---
title: Set up a development machine
type: guide
summary: Clone the repository, start a database and Lavalink, write the settings and run the bot, on the machine or in Docker.
audience: [agent, human]
covers: [global.json, Nuget.config, src/AzzyBot.Bot/Settings/AzzyBotSettings.json, src/AzzyBot.Bot/Modules/Core/Files/AppStats.json, docker-compose.dev.yml, dev.Dockerfile, .githooks/**]
last_reviewed: 2026-12-27
status: current
---

# Set up a development machine

Follow this guide once on each computer.
At its end the bot runs from your checkout and answers on a Discord server of your own.

## Before you start

- [Git](https://git-scm.com/) and the [.NET SDK](https://dotnet.microsoft.com/download) of the version that [global.json](../../global.json) names, or a later feature band of the same major version.
- PowerShell and Bash, in the versions of [what a computer needs](../500-operations/050-hooks.md#what-a-computer-needs).
- [Docker](https://docs.docker.com/get-started/), for the database and [Lavalink](https://lavalink.dev/).
- A Discord application with a bot token, made in the [Discord developer portal](https://discord.com/developers/applications).
- A Discord server of your own, which the bot treats as its home server.
- An [AzuraCast](https://www.azuracast.com/) instance, only for the commands that talk to one.

## Steps

### Clone and switch on the hooks

```bash
git clone https://github.com/Sella-GH/AzzyBot.git
cd AzzyBot
git config core.hooksPath .githooks
```

### Restore the packages

```bash
dotnet restore AzzyBot.slnx --configfile Nuget.config
```

Name the file, because NuGet finds [Nuget.config](../../Nuget.config) by itself only where the case of a file name does not matter.

### Start a database and Lavalink

The two compose files publish no port, so their services cannot serve a bot that runs outside Docker.
Start one container of each instead, from the root of the clone:

```bash
docker run -d --name azzybot-db -e POSTGRES_USER=azzybot -e POSTGRES_DB=azzybot -e POSTGRES_PASSWORD="<password>" -p 127.0.0.1:5432:5432 postgres:17-alpine
docker run -d --name azzybot-ms -p 127.0.0.1:2333:2333 -v "$PWD/src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml:/opt/Lavalink/application.yml" ghcr.io/lavalink-devs/lavalink:4-alpine
```

In Git Bash on Windows, put `MSYS_NO_PATHCONV=1` before the second command, because Git Bash otherwise rewrites the path of the mount ([Windows tooling](../000-handbook/200-windows-tooling.md)).

The bot creates and updates its tables itself when it starts.

### Write the settings file

Copy [src/AzzyBot.Bot/Settings/AzzyBotSettings.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings.json) to `AzzyBotSettings-Dev.json` in the same folder.
Git ignores the copy, and a Debug build stops at its start without it.
Set these values:

| Value | What it is |
|---|---|
| `BotToken` | The token of your Discord application |
| `ServerId` | The id of your home server |
| `ErrorChannelId`, `NotificationChannelId` | Ids of channels on that server |
| `EncryptionKey` | Exactly 32 letters, digits or signs of ASCII, under which the bot encrypts the stored AzuraCast values |
| `Password` under `DatabaseSettings` | The password that you gave the database container |

The other values of the copy already fit the two containers above.

### Run the bot

```bash
cd src/AzzyBot.Bot
dotnet run
```

Run it from this folder, because the bot reads `Settings/` and writes `Logs/` relative to the current directory.
For more detail in the log, run `dotnet run -- -LogLevel=Trace`, or choose the launch profile *Trace logs* in your editor.

The bot writes its invite address into the log.
It ends itself when it is not on the home server, so invite it there with that address after the first start and run it again.

## Run the bot in Docker

[docker-compose.dev.yml](../../docker-compose.dev.yml) runs the image `sellagh/azzybot:dev`, which is built from `main`, together with its database and Lavalink.

1. Make a folder outside the clone and copy `docker-compose.dev.yml` into it, because the folders that it mounts would otherwise appear in your checkout.
2. Create the folders that the file mounts, below `AzzyBot/` in that folder, so that Docker does not create them as `root`.
3. Copy [src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json) to `AzzyBot/Settings/AzzyBotSettings-Dev.json` and set the values above.
   Under `DatabaseSettings` add `User`, `DatabaseName` and `Password` with the values that the compose file gives its database, because the defaults of the bot differ.
4. Copy [application.yml](../../src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml) to `AzzyBot/Modules/MusicStreaming/Files/`.
5. Start the containers from that folder and follow the log:

   ```bash
   CURRENT_UID="$(id -u):$(id -g)" docker compose -f docker-compose.dev.yml up -d
   CURRENT_UID="$(id -u):$(id -g)" docker compose -f docker-compose.dev.yml logs -f AzzyBot
   ```

To run your checkout instead of the published image, first give the bot the facts of its build.
In [AppStats.json](../../src/AzzyBot.Bot/Modules/Core/Files/AppStats.json), replace the text of `CompilationDate` with a date such as `2026-01-31T12:00:00` and the text of `LocCS` with a number.
The bot does not start with the placeholders, which only the image workflow replaces.
Do not commit that change.

Then build the image in the clone:

```bash
docker build -f dev.Dockerfile --build-arg CONFIG=Docker-debug -t azzybot:local .
```

Then set `image: azzybot:local` and `pull_policy: never` for the service `AzzyBot` in your copy of the compose file.

## Check the result

```bash
docker ps
```

The list names both containers, and the log of the bot shows its invite address and no error.
On your server, typing `/` lists the commands of the bot.

## Related

- [Build and test](015-build-and-test.md) explains the configurations and the checks.
- [The architecture overview](../100-architecture/005-overview.md) says how the bot works.
- [Add a command](../300-guides/015-add-a-command.md).
