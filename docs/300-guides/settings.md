---
title: Change the settings of the bot
type: guide
summary: Every setting of your own AzzyBot, in the settings file and in the Compose file, with its default, and how to change the encryption key and the database password.
audience: [human]
covers: [docker-compose.yml, src/AzzyBot.Bot/Settings/AzzyBotSettings.cs, src/AzzyBot.Bot/Settings/CoreUpdaterSettings.cs, src/AzzyBot.Bot/Settings/DiscordStatusSettings.cs, src/AzzyBot.Bot/Settings/MusicStreamingSettings.cs, src/AzzyBot.Data/Settings/DatabaseSettings.cs]
last_reviewed: 2026-12-28
status: current
---

# Change the settings of the bot

This guide changes the settings of your own AzzyBot, which you have [installed](install.md).
The settings of one Discord server are [commands](set-up-your-server.md) and not part of this guide.

## Before you start

- A bot that runs, and a terminal in the folder that holds [docker-compose.yml](https://github.com/Sella-GH/AzzyBot/blob/main/docker-compose.yml).

## Steps

### Edit the settings file

Open [AzzyBot/Settings/AzzyBotSettings-Docker.json](https://github.com/Sella-GH/AzzyBot/blob/main/src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json) in your folder and change a value.
Your file lists only the settings that most people need.
Add any other setting from the tables below into its section, with a comma between two lines.

### Restart the bot

```bash
docker compose restart AzzyBot
docker compose logs -f AzzyBot
```

After a change of `docker-compose.yml` or `.env`, run `docker compose up -d` instead.
When a value is wrong, the log says which one, and the bot stops.

## Check the result

The log shows a line with `Starting AzzyBot` and no error after it.

## The settings file

### The bot

These settings are in the section `AzzyBotSettings`.

| Setting | Default | What it does |
|---|---|---|
| `BotToken` | none, required | The token of your bot |
| `ServerId` | none, required | The id of your home server, where the commands for the owner of the bot exist |
| `ErrorChannelId` | none, required | The channel where the bot reports its errors |
| `NotificationChannelId` | none, required | The channel for notices, such as a new version |
| `BotAnnouncementChannelId` | `0`, no channel | A channel that gets a copy of every message of `/admin send-bot-wide-message` |
| `AllowedPrivateHosts` | `[]` | The hosts without a public address that the bot may connect to |

### The database

These settings are in the section `DatabaseSettings`.

| Setting | Default | What it does |
|---|---|---|
| `EncryptionKey` | none, required | Exactly 32 characters, with which the bot encrypts what it stores about AzuraCast |
| `NewEncryptionKey` | empty | A new key of exactly 32 characters, to [change the key](#change-the-encryption-key) |
| `Host` | `AzzyBot-Db` | The host of the database |
| `Port` | `5432` | The port of the database |
| `User` | `azzybot` | The user of the database |
| `Password` | none | The password of the database, the same as in `AzzyBot/Secrets/database-password.txt`. With a version before 3.0.0, its default fits the Compose file |
| `DatabaseName` | `azzybot` | The name of the database |
| `DatabaseVersion` | empty | The version of your PostgreSQL, such as `"17.0"`, so that the bot writes its queries for it |
| `UseSsl` | `false` | Whether the connection to the database is encrypted |
| `SslMode` | `"Prefer"` | Read only with `UseSsl`: `Disable`, `Allow`, `Prefer`, `Require`, `VerifyCA` or `VerifyFull` |
| `SslNegotiation` | `"Postgres"` | Read only with `UseSsl`: `"Direct"` starts the encryption at once, which PostgreSQL 17 and newer allow |
| `SslRootCert` | empty | The root certificate of your database server, a file in `AzzyBot/Certificates` |
| `SslCert` | empty | Your client certificate, a file in `AzzyBot/Certificates` |
| `SslPassword` | empty | The password of the client certificate |

### The status of the bot on Discord

These settings are in the section `DiscordStatusSettings`.

| Setting | Default | What it does |
|---|---|---|
| `Activity` | `2` | What the bot does: `0` playing, `1` streaming, `2` listening to, `3` watching, `5` competing |
| `Doing` | `"Music"` | The text behind the activity |
| `Status` | `1` | `0` offline, `1` online, `2` idle, `4` do not disturb, `5` invisible |
| `StreamUrl` | empty | The web address of your stream, for the activity `1` |

### Music

These settings are in the section `MusicStreamingSettings`.

| Setting | Default | What it does |
|---|---|---|
| `LavalinkHost` | `AzzyBot-Ms` | The host of Lavalink |
| `LavalinkPort` | `2333` | The port of Lavalink |
| `LavalinkPassword` | as in [application.yml](https://github.com/Sella-GH/AzzyBot/blob/main/src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml) | The password of Lavalink. Change it in `AzzyBot/Modules/MusicStreaming/Files/application.yml` too |
| `LavalinkUseTls` | `false` | From version 3.0.0 on: whether the bot connects to Lavalink over HTTPS |

### Notices about updates

These settings are in the section `CoreUpdaterSettings`, and both are required.

| Setting | Value in the file | What it does |
|---|---|---|
| `DisplayChangelog` | `true` | The notice about a new version shows what has changed |
| `DisplayInstructions` | `true` | The notice about a new version says how to update |

### Allow an address that is not public

Since version 2.11.2 the bot connects only to AzuraCast instances with a public address and to the hosts in `AllowedPrivateHosts`.
Leave the list empty when the name of your AzuraCast resolves to a public address, also when it runs on the same machine as the bot.
This command shows the addresses of a name:

```bash
docker exec AzzyBot getent ahosts <name of your AzuraCast>
```

Add the host when you use a private address, `localhost`, the name of a container or a name with a private address.
Enter no `http://` and no port:

```json
"AllowedPrivateHosts": ["<host name or IP address>"],
```

- List a name only when you control its DNS records, and list the IP address otherwise.
- Every administrator of a Discord server with your bot can use a listed host.
- When the container has a proxy in `HTTP_PROXY` or `HTTPS_PROXY` with a private address, add the proxy to the list too.
- Every member who can use `/player play` can also open a listed host with it.

From version 2.11.3 on, Lavalink has a list of its own in `docker-compose.yml`.
To play the stations of an AzuraCast with a private address, also enter its IP address there, in the service `AzzyBot-Ms`:

```yaml
- ALLOWED_PRIVATE_ADDRESSES=<IP address>
```

Separate several addresses with spaces.
Add the IP address of your DNS server when that address is private and Lavalink finds no names, which happens with Docker 27 and older or when you set the DNS server for the container.

## The Compose file

These variables are under `environment` of the service `AzzyBot` in `docker-compose.yml`.

| Variable | Value in the file | What it does |
|---|---|---|
| `LOG_LEVEL` | `Information` | How much the log holds: `Trace`, `Debug`, `Information`, `Warning`, `Error`, `Critical` or `None` |
| `LOG_RETENTION_DAYS` | `7` | How many days the log files are kept |
| `SKIP_WAITING` | `false` | `true` starts the bot without waiting for the database and Lavalink, which can fail |
| `TZ` | `Europe/Berlin` | The time zone of the bot |

`CURRENT_UID` in the file `.env` is the user and group that the bot runs as.
The service `AzzyBot-Db` has `POSTGRES_DB` and `POSTGRES_USER`, which must match `DatabaseName` and `User`.
The database reads them only at its first start.

When other containers run on the same server, publish a port as `127.0.0.1:<port>:<port>` if only programs on the server itself use it, and no other machine or container.
A port that is published as `<port>:<port>` also answers at the public address of the server.

## Use your own database or Lavalink

Set `Host`, `Port`, `User`, `Password` and `DatabaseName` for your own database, or `LavalinkHost`, `LavalinkPort` and `LavalinkPassword` for your own Lavalink.
Then remove the service that you replace from `docker-compose.yml`, and also its line under `depends_on` of the service `AzzyBot`.

## Change the encryption key

### Enter the new key

Add the new key of exactly 32 characters as `NewEncryptionKey` in the section `DatabaseSettings`, and leave `EncryptionKey` as it is.

> [!WARNING]
> A wrong `EncryptionKey` makes the stored AzuraCast data unreadable.
> Keep a copy of both keys until the bot runs with the new one.

### Let the bot encrypt the data again

```bash
docker compose restart AzzyBot
docker compose logs -f AzzyBot
```

The bot encrypts the stored data with the new key and writes its settings file again, with the new key as `EncryptionKey`.

## Change the password of the database

### Change it in the database

This asks you for the new password twice:

```bash
docker exec -it AzzyBot-Db psql -U azzybot -d azzybot -c '\password azzybot'
```

### Change it for the bot

Write the new password into `AzzyBot/Secrets/database-password.txt` and into `Password` of your settings file.
With a version before 3.0.0, change `POSTGRES_PASSWORD` in `docker-compose.yml` instead of the file.
Then start the containers with the new values:

```bash
docker compose up -d --force-recreate
```

## Related

- [Install, update and remove the bot](install.md).
- [Set up the bot on your Discord server](set-up-your-server.md).
