---
title: Use the commands
type: guide
summary: Every command of AzzyBot with what it does and who may run it, from now playing and song requests to the commands for DJs and admins.
audience: [human]
covers: [src/AzzyBot.Bot/Commands/AzuraCast/*Group.cs, src/AzzyBot.Bot/Commands/General/AdminGroup.cs, src/AzzyBot.Bot/Commands/General/ConfigGroup.cs, src/AzzyBot.Bot/Commands/General/CoreGroup.cs, src/AzzyBot.Bot/Commands/General/LegalsGroup.cs]
last_reviewed: 2026-12-28
status: current
---

# Use the commands

AzzyBot is used with slash commands in Discord.
This guide lists them and says who may run each one.

## Before you start

- An administrator of the server has [accepted the legal terms](set-up-your-server.md#accept-the-legal-terms).
- For the commands of `azuracast`, `dj` and `music`, an AzuraCast instance [is added](set-up-your-server.md#add-your-azuracast-instance).

## Steps

### Find a command

Type `/` in a channel and choose AzzyBot, or run:

```text
/core help
```

The help lists the commands by group, and shows the groups `azuracast` and `config` to administrators only.

### Choose the options

Discord shows the options of a command while you type it.
For options such as a station, a song or a playlist, choose from the list that appears.

## Check the result

The bot answers in the channel or with a message that only you see.
When you may not run a command, the answer names the role to contact.

## Who may run what

A command asks for one of these:

| Who | What it means |
|---|---|
| Everyone | Every member who can use the command in the channel |
| DJ | A member with the DJ role of the station that the command names |
| Station admin | A member with the admin role of the station that the command names |
| Instance admin | A member with the admin role of the AzuraCast instance |
| Administrator | A member with the Discord permission Administrator on the server |
| Owner | The owner of the bot's application in the Discord developer portal |

From the first version after 2.11.2 on, one of the roles that a command asks for is enough.
With version 2.11.2 and older, only instance admins pass the commands that ask for a role.
The role of a station counts only for that station, so a command without a station is left to the instance admins.

Discord shows the commands of `azuracast` and `config` to administrators only.
To let other members use them, an administrator opens the server settings, then Integrations, then AzzyBot, and allows their role for these commands.
The bot still asks for the role in the tables below.

## Commands for everyone

| Command | What it does |
|---|---|
| `/music now-playing` | Shows the song that plays on a station |
| `/music search-song` | Searches a song in the requests channel of the station and offers to request it, when the station takes requests |
| `/music get-song-history` | Sends the songs of one day as a CSV file. The `date` is written as day/month/year, and it is today if you leave it out |
| `/music get-songs-in-playlist` | Sends the songs of a playlist as a CSV file |
| `/music upload-files` | Uploads a song to the station, in its upload channel only. You need the Discord permission Attach Files |
| `/core help` | Lists the commands |
| `/core stats info` | Shows information about the bot |
| `/core stats hardware` | Shows the hardware of the bot's server |
| `/core stats ping` | Shows how fast the bot answers |

The commands of `/player` play music in a voice channel, as [Play music in a voice channel](play-music.md) shows.
One of them, `/player streaming-nowplaying-embed`, is for DJs, admins of a station or of the instance, and administrators.

A file for `/music upload-files` has at most 50 MB, is of the type AAC, FLAC, M4A, MP3, OGG, OPUS or WAV and has tags for performer and title.

## Commands for DJs

DJs, station admins and instance admins run these commands.

| Command | What it does |
|---|---|
| `/dj add-internal-song-request` | Requests a song directly, so that it plays as soon as possible |
| `/dj delete-song-request` | Deletes the song request with the `request-id`, or all requests if you leave it out |
| `/dj skip-song` | Skips the current song, at most once every 30 seconds for each station |
| `/dj switch-playlist` | Switches to another playlist. `remove-old` says whether the other playlists are switched off |

## Commands for station and instance admins

| Command | Who | What it does |
|---|---|---|
| `/azuracast export-playlists` | Station admin, instance admin | Sends the playlists of a station in M3U or PLS format as a zip file |
| `/azuracast get-station-logs` | Station admin, instance admin | Shows a log of a station |
| `/azuracast start-station` | Station admin, instance admin | Starts a station |
| `/azuracast stop-station` | Station admin, instance admin | Stops a station |
| `/azuracast toggle-song-requests` | Station admin, instance admin | Switches song requests on or off |
| `/azuracast station-nowplaying-embed` | Station admin, instance admin | Puts a message with the current song into a channel and keeps it up to date. Leave out the channel to remove it |
| `/azuracast force-api-permission-check` | Station admin, instance admin | Checks what the API keys may do. Without a station, instance admins only |
| `/azuracast force-cache-refresh` | Station admin, instance admin | Reads the song list again. Without a station, instance admins only |
| `/azuracast force-online-check` | Instance admin | Checks whether the instance is online |
| `/azuracast force-update-check` | Instance admin | Looks for an update of AzuraCast |
| `/azuracast get-system-logs` | Instance admin | Shows a system log of AzuraCast |
| `/azuracast update-instance` | Instance admin | Updates AzuraCast |
| `/azuracast hardware-stats` | Administrator | Shows the hardware of the AzuraCast server |

## Commands to set up the server

[Set up the bot on your Discord server](set-up-your-server.md) shows how to use them.

| Command | Who |
|---|---|
| `/legals accept-legals` | Administrator |
| `/config add-azuracast`, `/config modify-core`, `/config get-settings`, `/config reset-settings` | Administrator |
| `/config add-azuracast-station`, `/config delete-azuracast`, `/config modify-azuracast`, `/config modify-azuracast-checks` | Instance admin |
| `/config delete-azuracast-station`, `/config modify-azuracast-station`, `/config modify-azuracast-station-checks` | Station admin, instance admin |
| `/core force-channel-permissions-check` | Administrator |

Only instance admins can change the number of a station with `/config modify-azuracast-station`.

## Commands for the owner of the bot

These commands exist only on the home server of the bot, and the owner also needs the permission Administrator there.

| Command | What it does |
|---|---|
| `/admin change-bot-status` | Changes the status of the bot |
| `/admin get-joined-server` | Lists the servers that the bot is on, or shows one |
| `/admin remove-joined-server` | Removes the bot from a server |
| `/admin reset-legals` | Makes the servers accept the legal terms again |
| `/admin send-bot-wide-message` | Sends a message to the servers of the bot |
| `/admin view-logs` | Sends the log files of the bot |

## Related

- [Play music in a voice channel](play-music.md).
- [Create the API keys of AzuraCast](azuracast-api-keys.md).
