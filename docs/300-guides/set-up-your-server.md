---
title: Set up the bot on your Discord server
type: guide
summary: Accept the legal terms, name the admin role and channel of the bot and add your AzuraCast instance and its stations.
audience: [human]
covers: [src/AzzyBot.Bot/Commands/General/ConfigGroup.cs, src/AzzyBot.Bot/Commands/General/LegalsGroup.cs]
last_reviewed: 2026-12-28
status: current
---

# Set up the bot on your Discord server

This guide connects a Discord server with your AzuraCast, after the bot has joined the server.
It is the same for your own bot and for the bot of the maintainer, which you can [invite](https://discord.com/discovery/applications/1270502179936931840).

## Before you start

- The bot is on your server, and you have the permission Administrator there.
- You have a role for the admins of the bot, one for the admins of your AzuraCast instance and one for the admins of each station.
  A role for the DJs of a station is optional, and `@everyone` cannot be used for any of them.
- You have text channels for the admins of the bot, for notices, for outages and for song requests.
  The bot needs View Channel, Send Messages, Embed Links and Attach Files in them.
- You have the [API keys of AzuraCast](azuracast-api-keys.md).
- Your AzuraCast has a public address.
  With your own bot you can [allow another one](settings.md#allow-an-address-that-is-not-public).

## Steps

### Accept the legal terms

```text
/legals accept-legals
```

Read the terms and select Accept Legals within 30 minutes.
Until then the bot refuses its other commands, and it leaves a server 3 days after it has reminded it of the terms.

### Name the admin role and channel of the bot

```text
/config modify-core
```

Choose both `admin-role` and `admin-channel`.
A server without them gets a reminder, and the bot leaves it 7 days later.
The home server of your own bot is never left.

### Add your AzuraCast instance

```text
/config add-azuracast
```

Fill in the options:

| Option | What to enter |
|---|---|
| `url` | The address of your AzuraCast. Without `http://` or `https://` the bot adds `https://` |
| `api-key` | The administrator API key |
| `instance-admin-group` | The role of the admins of the instance |
| `notification-channel` | The channel for notices, such as a missing permission |
| `outages-channel` | The channel for the message that the instance is offline |
| `server-status` | Whether the bot checks every 15 minutes that the instance is online |
| `updates` | Whether the bot looks for updates of AzuraCast every 6 hours, which needs All Permissions |
| `updates-changelog` | Whether the notice about an update shows what has changed |

Discord shows the answer only to you.

### Add each station

```text
/config add-azuracast-station
```

The members of the instance admin role run this command.
Fill in the options, and leave the optional ones away if you do not need them:

| Option | What to enter |
|---|---|
| `station` | The station, chosen from the list |
| `admin-group` | The role of the admins of this station |
| `requests-channel` | The channel in which members search and request songs |
| `show-playlist` | Whether the current playlist is shown with the song that plays |
| `file-changes` | Whether the bot looks every hour for new and removed files and reports them |
| `upload-channel` | Optional: the channel in which members upload files, which switches the upload on |
| `upload-path` | Optional: the folder of the station for these files, such as `/Requests` |
| `api-key` | Optional: the [API key of the station](azuracast-api-keys.md#create-a-key-for-a-station) |
| `dj-group` | Optional: the role of the DJs of this station |

## Check the result

```text
/music now-playing
```

Choose your station.
The bot answers with the song that plays on it.

## Change or remove the configuration

| Command | What it does |
|---|---|
| `/config modify-core` | Changes the admin role or channel of the bot |
| `/config modify-azuracast` | Changes the address, the key, the role or the channels of the instance |
| `/config modify-azuracast-checks` | Switches the checks of the status and of updates on or off |
| `/config modify-azuracast-station` | Changes a station |
| `/config modify-azuracast-station-checks` | Switches the check of the files of a station on or off |
| `/config get-settings` | Sends you the settings of your server in a direct message |
| `/config delete-azuracast-station` | Removes a station |
| `/config delete-azuracast` | Removes the instance and its stations |
| `/config reset-settings` | Deletes all settings of your server, after you have confirmed within a minute |

A new `url` in `/config modify-azuracast` needs the administrator API key in the same command.
The bot then deletes the keys of the stations, which use the administrator key until you enter new ones.

> [!WARNING]
> The message of `/config get-settings` holds your API keys.
> Delete it when you have read it, and do not forward it.

> [!WARNING]
> `/config delete-azuracast`, `/config delete-azuracast-station` and `/config reset-settings` delete settings that cannot be restored.
> Only `reset-settings` asks you to confirm first.

## What the bot does by itself

The bot also checks every 12 hours that its API keys reach what they need, and that it may still write into its channels.
When the instance is offline, the commands of a station say so and name the role to contact.

## Related

- [Use the commands](commands.md).
- [Play music in a voice channel](play-music.md).
