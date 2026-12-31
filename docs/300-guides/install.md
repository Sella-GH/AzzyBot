---
title: Install the bot
type: guide
summary: Run your own AzzyBot with Docker, from the bot account on Discord to the first start, bring it to a new version, choose another image and remove the bot again.
audience: [human]
covers: [docker-compose.yml, src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json]
last_reviewed: 2026-12-30
status: current
---

# Install the bot

You can run your own AzzyBot on a Linux server with [Docker](https://docs.docker.com/engine/install/) and [Docker Compose](https://docs.docker.com/compose/install/).
It starts three containers: the bot, its database and [Lavalink](https://github.com/lavalink-devs/Lavalink), which plays the music.
If you only want to use AzzyBot, [invite the hosted bot](https://discord.com/discovery/applications/1270502179936931840) and [set up your server](set-up-your-server.md) instead.

## Create the bot on Discord

1. Create an application in the [Discord developer portal](https://discord.com/developers/applications).
2. Open Bot in its menu, reset the token and copy it for the settings.
3. Leave the privileged gateway intents off, because the bot needs none of them.
4. Turn off Public Bot if nobody but you shall add the bot to a server.

> [!WARNING]
> Anyone who has the token controls your bot.
> Never post it, and reset it in the developer portal if somebody else has seen it.

## Download the bot

Download `<version>-docker.zip` from the [latest release](https://github.com/Sella-GH/AzzyBot/releases/latest) to your server and unpack it into a new folder:

```bash
mkdir AzzyBot
cd AzzyBot
unzip <path to the archive>/<version>-docker.zip
echo "CURRENT_UID=$(id -u):$(id -g)" > .env
```

The last line lets the bot run as your user, so that it can write into its folders.
Run every later command in this folder, which holds [`docker-compose.yml`](settings.md#change-the-compose-file).

## Fill in the settings

Open `AzzyBot/Settings/AzzyBotSettings-Docker.json` and fill in these values:

| Setting | What to enter |
|---|---|
| `BotToken` | The token of your bot, in quotes |
| `ServerId` | The id of your own Discord server, the home server of the bot. Only there you find the commands for the owner of the bot |
| `ErrorChannelId` | The id of a channel on your home server, where the bot reports its errors |
| `NotificationChannelId` | The id of a channel on your home server for notices, such as a new version |
| `EncryptionKey` | Exactly 32 characters in quotes, with which the bot encrypts what it stores about AzuraCast |

To copy an id, turn on Developer Mode under Advanced in your Discord settings, and then right-click the server or the channel.
This command prints an encryption key:

```bash
openssl rand -hex 16
```

> [!WARNING]
> Without the encryption key, the stored AzuraCast data of every server is lost.
> Keep a copy of the key in a safe place, and change it only as [the settings](settings.md#change-the-encryption-key) show.

If your AzuraCast has no public address, also read [how to allow it](settings.md#allow-a-private-address).

## Start the bot

```bash
docker compose up -d
docker compose logs -f AzzyBot
```

After about half a minute, the log shows `Invite me using the following url:` with an address.
Open it and add the bot to your home server.
Until then the bot stops and starts again, and the log says `I'm not inside the server with the id`.
Ctrl+C closes the log, and the bot keeps running.

To play music, the role of the bot also needs the permissions Connect and Speak.
When the bot is online, [set up your server](set-up-your-server.md).

## Update the bot

The bot writes into your notification channel when a new version is out.

1. Read the breaking changes of every [release](https://github.com/Sella-GH/AzzyBot/releases) that is newer than yours.
   The log shows your version in the line with `Starting AzzyBot`.
2. Download `<version>-docker.zip` and unpack it into a separate folder.
3. Copy the new `docker-compose.yml` over yours, and enter your own changes again.

> [!WARNING]
> Unpacking the new archive over your folder replaces your settings with empty ones, and with them your encryption key.
> Unpack it somewhere else and copy only the files that you need.

Then start the new version:

```bash
docker compose up -d
docker compose logs -f AzzyBot
```

## Choose another image

`docker-compose.yml` names the image `sellagh/azzybot:latest`, which always gives you the newest version.
Change that line for another image, from version 2.11.2 on:

| Image | What you get |
|---|---|
| `sellagh/azzybot:<version>` | One version, until you change the line |
| `sellagh/azzybot:<version>-alpine` | The smaller image, also as `latest-alpine` |
| `ghcr.io/sella-gh/azzybot:<version>` | The same images from GitHub |

## Stop or remove the bot

This stops the bot and keeps all data, and `docker compose up -d` starts it again:

```bash
docker compose down
```

To remove the bot for good, delete the containers together with the data:

> [!WARNING]
> This deletes the database, with the settings and the AzuraCast keys of every Discord server.

```bash
docker compose down --volumes --rmi all
```

Then delete the folder of the bot, and its application in the [Discord developer portal](https://discord.com/developers/applications).
