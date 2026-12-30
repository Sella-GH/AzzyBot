---
title: Play music
type: guide
summary: Let AzzyBot play your station or a track in a voice channel, control the player, keep a message with the current song and find the bot among the listeners of your station.
audience: [human]
covers: [src/AzzyBot.Bot/Commands/MusicStreaming/PlayerGroup.cs, src/AzzyBot.Bot/Modules/MusicStreaming/Files/application.yml]
last_reviewed: 2026-12-30
status: current
---

# Play music

AzzyBot plays your station or a single track in a voice channel.
An administrator first [accepts the legal terms](set-up-your-server.md#accept-the-legal-terms), and the bot needs the permissions Connect and Speak in the channel.

## Play your station

Join a voice channel and run:

```text
/player play-mount
```

Choose the `station` and one of its mount points.
The list shows the bitrate and the listeners of each one, and marks the one that the bot plays with "(Currently Playing)".
Your server needs [its AzuraCast](set-up-your-server.md#add-your-azuracast) for this command.

## Play a track

```text
/player play
```

Choose SoundCloud as the `provider`, which is the only one, and enter the link of the track.
You need no AzuraCast for it.

On your own bot, switch SoundCloud on first: set `soundcloud: true` in `AzzyBot/Modules/MusicStreaming/Files/application.yml`, and then restart Lavalink:

```bash
docker compose restart AzzyBot-Ms
```

## Control the player

| Command | What it does |
|---|---|
| `/player now-playing` | Shows what plays |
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

## Show the current song

```text
/player streaming-nowplaying-embed
```

Choose a channel, and the bot keeps a message there up to date with what it plays.
Run the command without a channel to remove the message.
It is for DJs, station admins, instance admins and administrators of the server.

## Find the bot in AzuraCast

While it plays a station, the bot counts as a listener.
In the report of the listeners, look for the public IP address of the server that the bot runs on.
In the logs of your web server, its requests to the API carry the user agent `AzzyBot/<version>`.
