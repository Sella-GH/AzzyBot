---
title: Play music in a voice channel
type: guide
summary: Let AzzyBot play your station or a track in a voice channel, manage the queue and the volume, and find the bot among the listeners of your station.
audience: [human]
covers: [src/AzzyBot.Bot/Commands/MusicStreaming/PlayerGroup.cs, src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml]
last_reviewed: 2026-12-28
status: current
---

# Play music in a voice channel

This guide lets the bot play your station or a single track in a voice channel.
The music comes through [Lavalink](https://github.com/lavalink-devs/Lavalink), which your own bot [starts with it](install.md), so there is nothing more to set up.

## Before you start

- An administrator of the server has [accepted the legal terms](set-up-your-server.md#accept-the-legal-terms).
- You have the permission Connect in the voice channel, and the bot has Connect and Speak.
- To play a station, the server has [added its AzuraCast](set-up-your-server.md#add-your-azuracast-instance) and the instance is online.

## Steps

### Join a voice channel

Join a voice channel yourself.

### Play your station

```text
/player play-mount
```

Choose the `station` and the `mount-point`.
The list of mount points shows the bitrate and the listeners, and marks the one that the bot plays with "(Currently Playing)".
`volume` is optional and counts only when no music plays yet.
Without it the bot takes the volume that `/player change-volume` has saved, or 50.

### Or play a track

```text
/player play
```

Choose the `provider`, for which SoundCloud is the one choice, and enter the link of the track as `track`.
This needs the SoundCloud source of Lavalink, which is on in the [application.yml](https://github.com/Sella-GH/AzzyBot/blob/main/src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml) of version 3.0.0 and newer.
With an older version, whoever runs the bot switches it on with `soundcloud: true` in `AzzyBot/Modules/MusicStreaming/Files/application.yml` and restarts the container `AzzyBot-Ms`.

## Check the result

The bot is in your voice channel and you hear the music.
`/player now-playing` shows what plays.

## Control the player

| Command | What it does |
|---|---|
| `/player pause` | Pauses the music |
| `/player resume` | Plays on |
| `/player skip` | Skips one song, or as many as `count` says |
| `/player queue` | Shows the songs that are waiting |
| `/player queue-clear` | Removes the song with the `song-number` from the queue, or all songs if you leave it out |
| `/player history` | Shows the songs that the bot has played |
| `/player change-volume` | Sets the volume from 0 to 100. `save-state` keeps it for later |
| `/player stop` | Stops the music. `leave` also lets the bot leave the channel |
| `/player join` | Brings the bot into your voice channel |
| `/player leave` | Lets the bot leave the voice channel |

## Keep a message with the current song

```text
/player streaming-nowplaying-embed
```

Choose a channel, and the bot keeps a message there up to date with what it plays.
Run the command without a channel to remove the message.
The DJs and admins of the stations, the instance admins and the administrators of the server may run it.

## Find the bot among the listeners

While it plays a station, the bot is a listener like any other.
In the report of the listeners in AzuraCast, find it by the public IP address of the server that the bot runs on.
The requests that the bot sends to the API of AzuraCast carry the user agent `AzzyBot/<version>`, for the logs of your web server.

## Related

- [Use the commands](commands.md).
