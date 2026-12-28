---
title: Install, update and remove the bot
type: guide
summary: Run your own AzzyBot with Docker, from the bot account on Discord to the first start, bring it to a new version and remove it again.
audience: [human]
covers: [docker-compose.yml, src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json]
last_reviewed: 2026-12-28
status: current
---

# Install, update and remove the bot

This guide runs your own AzzyBot on a server with Docker, brings it to a new version and removes it again.
You do not need it to use the AzzyBot that its maintainer runs, which you can [invite](https://discord.com/discovery/applications/1270502179936931840) to your server.

The bot is released for Docker only, so there is no program for Windows or Linux that runs without Docker.
Its [docker-compose.yml](https://github.com/Sella-GH/AzzyBot/blob/main/docker-compose.yml) starts three containers: the bot, its database and [Lavalink](https://github.com/lavalink-devs/Lavalink), which plays the music.

## Before you start

- A Linux server with [Docker Engine](https://docs.docker.com/engine/install/) and [Docker Compose](https://docs.docker.com/compose/install/), and a user that may run `docker`.
- A Discord server of your own.
  It becomes the home server of the bot, and only there the commands for the owner of the bot exist.
- Developer Mode in Discord, so that you can copy ids: open User Settings, then Advanced, and turn on Developer Mode.
  A right-click on a server or a channel then offers to copy its id.

## Steps

### Create the bot on Discord

1. Open the [Discord developer portal](https://discord.com/developers/applications) and create a new application.
2. Open Bot in the menu of the application and reset the token.
3. Copy the token and keep it for the settings.

Turn off Public Bot on the same page if nobody but you shall add the bot to a server.
The bot needs none of the privileged gateway intents, so leave them off.

> [!WARNING]
> Anyone who has the token controls your bot.
> Never post it, and reset it in the developer portal if somebody else has seen it.

### Download the release

Open the [latest release](https://github.com/Sella-GH/AzzyBot/releases/latest) and download `<version>-docker.zip` to your server.
Then unpack it into a new folder:

```bash
mkdir AzzyBot
cd AzzyBot
unzip <path to the archive>/<version>-docker.zip
```

The folder now holds `docker-compose.yml` and a folder `AzzyBot` with the settings.
Run every later command of this guide in the folder that holds `docker-compose.yml`.

### Set the user of the bot

The bot writes into its folders, so its container runs as your user.
Write your user id and group id into the file `.env` beside `docker-compose.yml`:

```bash
echo "CURRENT_UID=$(id -u):$(id -g)" > .env
```

Docker Compose reads this file with every command, so you do this once.

### Create the password of the database

From the first version after 2.11.2 on, the password of the database stands in a file that you create.
With version 2.11.2 and older, skip this step, because the password is already set.

```bash
mkdir -p AzzyBot/Secrets
openssl rand -hex 24 > AzzyBot/Secrets/database-password.txt
cat AzzyBot/Secrets/database-password.txt
```

The last command prints the password, which you enter into the settings in the next step.
The database takes it over at its first start, and a later change of the file alone does not change it.

### Fill in the settings

Open [AzzyBot/Settings/AzzyBotSettings-Docker.json](https://github.com/Sella-GH/AzzyBot/blob/main/src/AzzyBot.Bot/Settings/AzzyBotSettings-Docker.json) in your folder and fill in these values.
Leave the other lines of the file as they are.

| Setting | What to enter |
|---|---|
| `BotToken` | The token of your bot, in quotes |
| `ServerId` | The id of your home server, without quotes |
| `ErrorChannelId` | The id of a channel on your home server, where the bot reports its errors |
| `NotificationChannelId` | The id of a channel on your home server for notices, such as a new version |
| `EncryptionKey` | Exactly 32 characters in quotes, with which the bot encrypts what it stores about AzuraCast |
| `Password` | The password of the database in quotes, in the section `DatabaseSettings`. Add the line, because the file has none |

This command prints 32 random characters for the encryption key:

```bash
openssl rand -hex 16
```

With version 2.11.2 and older, leave the line `Password` out.
The section of the database then looks like this:

```json
"DatabaseSettings": {
  "EncryptionKey": "<32 characters>",
  "NewEncryptionKey": null,
  "Password": "<password of the database>"
},
```

> [!WARNING]
> Without the encryption key, the stored AzuraCast data of every server is lost.
> Keep a copy of the key in a safe place, and change it only as [Change the settings](settings.md#change-the-encryption-key) says.

If your AzuraCast has no public address, also read [how to allow it](settings.md#allow-an-address-that-is-not-public).

### Start the bot

```bash
docker compose up -d
docker compose logs -f AzzyBot
```

The bot first waits half a minute, so that the database and Lavalink are ready.
The log then shows a line with `Starting AzzyBot`, and later `Invite me using the following url:` with an address.
Press Ctrl+C to leave the log, which does not stop the bot.

### Add the bot to your home server

Open the address from the log, choose your home server and confirm.
Until the bot is on that server, it writes `I'm not inside the server with the id` into the log and stops.
Docker starts it again by itself, so it stays up soon after you have added it.

To play music, the bot also needs the permissions Connect and Speak, which you give its role in the settings of your server.

## Check the result

```bash
docker compose ps
docker compose logs --tail 50 AzzyBot
```

The three containers are listed as running, the log ends without an error and Discord shows the bot as online on your home server.
Continue with [Set up the bot on your Discord server](set-up-your-server.md).

## Stop and start the bot

This stops the containers and keeps all data:

```bash
docker compose down
```

This starts them again:

```bash
docker compose up -d
```

## Update the bot

The bot writes a notice into your notification channel when a new version is out.

### Read what the new version asks of you

The log shows your version in the line with `Starting AzzyBot`.
On the page of the [releases](https://github.com/Sella-GH/AzzyBot/releases), read the breaking changes and the other things to do before an update of every release that is newer than yours.

### Copy the new Compose file

Download `<version>-docker.zip` of the new release and unpack it into a folder of its own.
Copy its `docker-compose.yml` over yours, and repeat the changes that you had made in your file.

> [!WARNING]
> Unpacking the new archive over your folder replaces your settings with the empty ones of the archive, and with them your encryption key.
> Unpack it somewhere else and copy only the files that you need.

### Move the password of the database into its file

Do this once when you come from version 2.11.2 or older to a newer one.
The new `docker-compose.yml` reads the password from a file, and your database keeps the password that it has.
Take the value of `POSTGRES_PASSWORD` from your old `docker-compose.yml`:

```bash
mkdir -p AzzyBot/Secrets
printf '%s' '<your present password>' > AzzyBot/Secrets/database-password.txt
```

Enter the same password as `Password` in the section `DatabaseSettings` of your settings file.
Check that the file `.env` holds `CURRENT_UID` as [Set the user of the bot](#set-the-user-of-the-bot) shows, because the new Compose file does not start without it.
You can [change the password](settings.md#change-the-password-of-the-database) later.

### Start the new version

```bash
docker compose up -d
docker compose logs -f AzzyBot
```

Compose downloads the new images and starts the containers again.
The log shows the new version.

From the first version after 2.11.2 on, every release has version tags.
To stay on one version, write its tag instead of `latest` behind the image of the bot, such as `sellagh/azzybot:<version>`.
The images are then also on GitHub as `ghcr.io/sella-gh/azzybot`, and a tag that ends in `-alpine` names the smaller image.

## Remove the bot

### Delete the containers and the data

> [!WARNING]
> This deletes the database, with the settings and the AzuraCast keys of every Discord server.
> Use `docker compose down` instead if you want to come back later, which keeps the data.

```bash
docker compose down --volumes --rmi all
```

### Delete the folder and the application

Delete the folder of the bot, which holds your settings and logs.
Delete the application in the [Discord developer portal](https://discord.com/developers/applications) if you do not need it any more.

## Related

- [Change the settings of the bot](settings.md).
- [Set up the bot on your Discord server](set-up-your-server.md).
