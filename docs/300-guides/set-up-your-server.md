---
title: Set up your server
type: guide
summary: Accept the legal terms, name the admin role and channel of the bot, add your AzuraCast instance and its stations, and change or remove these settings later.
audience: [human]
covers: [src/AzzyBot.Bot/Commands/General/ConfigGroup.cs, src/AzzyBot.Bot/Commands/General/LegalsGroup.cs]
last_reviewed: 2026-12-30
status: current
---

# Set up your server

Four commands connect your Discord server with your AzuraCast.
[Invite the hosted bot](https://discord.com/discovery/applications/1270502179936931840) or [install your own](install.md) first, and run the commands as an administrator of the Discord server.

## Accept the legal terms

```text
/legals accept-legals
```

Read the terms and select Accept Legals within 30 minutes.
Until you accept them, the bot refuses its other commands.
It reminds you of the terms and leaves the server 3 days later.

## Name the bot admins

```text
/config modify-core
```

Choose a role as `admin-role` and a text channel as `admin-channel`.
Without both of them the bot sends you a reminder, and it leaves the server 7 days later.
It never leaves the home server of your own bot.

In this channel and in every other one that you choose on this page, the bot needs the permissions View Channel, Send Messages, Embed Links and Attach Files.
Do not choose `@everyone` for any of the roles.

## Add your AzuraCast

You need an [administrator API key](azuracast-api-keys.md) for this step.
Your AzuraCast needs a public address, unless your own bot [allows another one](settings.md#allow-a-private-address).

```text
/config add-azuracast
```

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

## Add a station

Give yourself the role of the instance admins, and run this command once for each station:

```text
/config add-azuracast-station
```

| Option | What to enter |
|---|---|
| `station` | The station, chosen from the list |
| `admin-group` | The role of the admins of this station |
| `requests-channel` | The channel in which members search and request songs |
| `show-playlist` | Whether the current playlist is shown with the song that plays |
| `file-changes` | Whether the bot looks every hour for new and removed files and reports them |
| `upload-channel` | Optional: the channel in which members upload files, which switches the upload on |
| `upload-path` | Optional: the folder of the station for these files, such as `/Requests` |
| `api-key` | Optional: the [API key of the station](azuracast-api-keys.md#create-a-station-key) |
| `dj-group` | Optional: the role of the DJs of this station |

Your server is ready now.
Try it with `/music now-playing`, and see [all commands](commands.md) for the rest.

## Change the settings

| Command | What it does |
|---|---|
| `/config get-settings` | Sends you the settings of your server in a direct message |
| `/config modify-core` | Changes the admin role or channel of the bot |
| `/config modify-azuracast` | Changes the address, the key, the role or the channels of the instance |
| `/config modify-azuracast-checks` | Switches the checks of the status and of updates on or off |
| `/config modify-azuracast-station` | Changes a station |
| `/config modify-azuracast-station-checks` | Switches the check of the files of a station on or off |

> [!WARNING]
> The message of `/config get-settings` holds your API keys.
> Delete it when you have read it, and do not forward it.

When you change the `url` of the instance, enter its administrator API key in the same command.
The bot then deletes the keys of the stations, which use the administrator key until you enter new ones.

## Remove the settings

| Command | What it does |
|---|---|
| `/config delete-azuracast-station` | Removes a station |
| `/config delete-azuracast` | Removes the instance and its stations |
| `/config reset-settings` | Removes all settings of your server |

> [!WARNING]
> These commands delete settings that cannot be restored.
> Only `/config reset-settings` asks you to confirm first.
