---
title: Set up a development machine
type: guide
summary: Clone the repository, start a database and Lavalink, write the settings and run the bot, on the machine or in Docker.
audience: [agent, human]
covers: [global.json, Nuget.config, src/AzzyBot.Bot/Settings/AzzyBotSettings.json, docker-compose.yml, docker-compose.dev.yml, ubuntu.Dockerfile, .githooks/**]
last_reviewed: 2026-12-28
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
| `AllowedPrivateHosts` | Only for an AzuraCast instance whose address is not public: a list of host names or IP addresses, such as `["localhost"]` |
| `EncryptionKey` | Exactly 32 letters, digits or signs of ASCII, under which the bot encrypts the stored AzuraCast values |
| `Password` under `DatabaseSettings` | The password that you gave the database container |

The other values of the copy already fit the two containers of [Start a database and Lavalink](#start-a-database-and-lavalink).

### Run the bot

```bash
cd src/AzzyBot.Bot
dotnet run
```

The build copies your settings file next to the program, below `artifacts/bin/AzzyBot.Bot/debug/`, and the bot reads `Settings/` and `Certificates/` and writes `Logs/` there.
A change of the encryption key is written into that copy, so carry the new key over into your file.
For more detail in the log, run `dotnet run -- -LogLevel=Trace`, or choose the launch profile *Trace logs* in your editor.

The bot writes its invite address into the log.
It ends itself when it is not on the home server, so invite it there with that address after the first start and run it again.

## Run the bot in Docker

[docker-compose.yml](../../docker-compose.yml) runs the released bot with its database and Lavalink.
[docker-compose.dev.yml](../../docker-compose.dev.yml) holds only what differs for the image `sellagh/azzybot:dev`, which is built from `main`, so Docker Compose gets both files, in this order.

1. Make a folder outside the clone and copy both files into it, because the folders that they mount would otherwise appear in your checkout.
2. Create the folders that the files mount, below `AzzyBot/` in that folder, so that Docker does not create them as `root`.
3. Write a password for the database into the new file `AzzyBot/Secrets/database-password.txt`.
4. Copy [src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json](../../src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json) to `AzzyBot/Settings/AzzyBotSettings-Dev.json` and set the values that [Write the settings file](#write-the-settings-file) lists, with the password of `database-password.txt` as `Password`.
   Under `DatabaseSettings` add `User` and `DatabaseName` with the values that `docker-compose.dev.yml` gives its database, because the defaults of the bot differ.
5. Copy [application.yml](../../src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml) to `AzzyBot/Modules/MusicStreaming/Files/`.
6. Write the user that the bot runs as into the file `.env`, start the containers from that folder and follow the log:

   ```bash
   printf 'CURRENT_UID=%s:%s\n' "$(id -u)" "$(id -g)" > .env
   docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d
   docker compose -f docker-compose.yml -f docker-compose.dev.yml logs -f AzzyBot
   ```

To run your checkout instead of the published image, build it in the clone:

```bash
docker build -f ubuntu.Dockerfile --build-arg CONFIG=Debug -t azzybot:local .
```

Then set `image: azzybot:local` and add `pull_policy: never` for the service `AzzyBot` in your copy of `docker-compose.dev.yml`.

## Check the result

```bash
docker ps
```

The list names both containers, and the log of the bot shows its invite address and no error.
On your server, typing `/` lists the commands of the bot.

## Related

- [Build and test](015-build-and-test.md) explains the configurations and the checks.
- [The architecture overview](../100-architecture/005-overview.md) says how the bot works.
- [Add a command](035-add-a-command.md).
