# AzzyBot

AzzyBot brings your [AzuraCast](https://github.com/AzuraCast/AzuraCast) web radio into Discord: your community listens, requests songs and runs the station together, without leaving the server.

[Documentation](https://github.com/Sella-GH/AzzyBot/blob/main/docs/README.md) · [Guides](https://azzybot.github.sellara.dev) · [Report a bug](https://github.com/Sella-GH/AzzyBot/issues/new?template=10-bug-report.yml) ·
[Request a feature](https://github.com/Sella-GH/AzzyBot/issues/new?template=20-feature-request.yml) · [Invite AzzyBot](https://discord.com/discovery/applications/1270502179936931840) · [Discord community](https://discord.gg/8j6kRAJ5AY)

[![Downloads](https://img.shields.io/github/downloads/Sella-GH/AzzyBot/total)](https://github.com/Sella-GH/AzzyBot/releases)
[![Downloads of the latest release](https://img.shields.io/github/downloads/Sella-GH/AzzyBot/latest/total)](https://github.com/Sella-GH/AzzyBot/releases/latest)
[![Docker pulls](https://img.shields.io/docker/pulls/sellagh/azzybot)](https://hub.docker.com/r/sellagh/azzybot)
[![Contributors](https://img.shields.io/github/contributors/Sella-GH/AzzyBot?color=dark-green)](https://github.com/Sella-GH/AzzyBot/graphs/contributors)
[![Issues](https://img.shields.io/github/issues/Sella-GH/AzzyBot)](https://github.com/Sella-GH/AzzyBot/issues)
[![Pull requests](https://img.shields.io/github/issues-pr/Sella-GH/AzzyBot)](https://github.com/Sella-GH/AzzyBot/pulls)
[![Licence](https://img.shields.io/badge/licence-AGPL--3.0-blue)](https://github.com/Sella-GH/AzzyBot/blob/main/LICENSE)

## About

AzzyBot is a Discord bot for communities with a web radio.
Listeners hear the station in a voice channel and request songs, DJs change what plays, and admins hear about it in Discord when something is wrong with the server.
Each station has its own roles, so everyone gets the commands that fit.
Until version 3.0.0 is out, only the admins of the AzuraCast instance can run the commands for the admins and DJs of a station.

The commands for a station need an AzuraCast instance.
Without one, AzzyBot still plays tracks from SoundCloud in a voice channel, with a queue, a history and a volume for each server.

### Features

[Every command](https://azzybot.github.sellara.dev/guides/commands.html) has its place in the guide, with who may run it.

**Listen**

- [Play your station](https://azzybot.github.sellara.dev/guides/play-music.html) in a voice channel, from any of its mount points.
- Play tracks from SoundCloud, and pause, skip or queue them.
- See what plays in a message that keeps itself up to date.

**Request songs**

- Search the songs of a station and request one.
- See what played on a day, and which songs a playlist holds.
- Upload your own songs in the channel that the station names for it.

**Run the station**

- Skip a song, switch the playlist and put a song next in line, as a DJ.
- Remove a request that does not fit, or stop taking requests for a while.
- Start and stop a station, and export its playlists.

**Watch the server**

- [Get a message](https://azzybot.github.sellara.dev/guides/set-up-your-server.html) when the instance goes offline, when it has an update and when files of a station change.
- Install the update of AzuraCast with one command.
- Read the logs and the load of the server.

### State

AzzyBot is published as [releases](https://github.com/Sella-GH/AzzyBot/releases), with container images on [Docker Hub](https://hub.docker.com/r/sellagh/azzybot) and on [GitHub](https://github.com/Sella-GH/AzzyBot/pkgs/container/azzybot).
The maintainer also hosts the bot, so you can use it without a server of your own.

## Get started

### Use the hosted bot

1. [Invite AzzyBot](https://discord.com/discovery/applications/1270502179936931840) to your Discord server.
2. Run `/legals accept-legals` there as an administrator.
3. [Set up your server](https://azzybot.github.sellara.dev/guides/set-up-your-server.html), which adds your AzuraCast instance and its stations.

`/core help` lists the commands.

### Run your own bot

You need [Docker with Docker Compose](https://docs.docker.com/compose/) and a Discord application with a bot token.
Download the archive of the [latest release](https://github.com/Sella-GH/AzzyBot/releases/latest), and follow the guide to [install the bot](https://azzybot.github.sellara.dev/guides/install.html).
It takes you from the bot account on Discord to the first start, and it also says how to update and remove the bot.

## Contribute

Contributions of every size are welcome, from a typo to a new feature.
[CONTRIBUTING.md](https://github.com/Sella-GH/AzzyBot/blob/main/CONTRIBUTING.md) takes you from the first idea to a merged pull request, the [documentation index](https://github.com/Sella-GH/AzzyBot/blob/main/docs/README.md) lists every document, and the [code of conduct](https://github.com/Sella-GH/AzzyBot/blob/main/CODE_OF_CONDUCT.md) applies to everyone who takes part.
The [release runbook](https://github.com/Sella-GH/AzzyBot/blob/main/docs/500-operations/025-releases.md) says how a new version is published.

## Get help

- Ask a question on [Discord](https://discord.gg/8j6kRAJ5AY) or in the [discussions](https://github.com/Sella-GH/AzzyBot/discussions).
- Report a bug or suggest a feature with the [issue forms](https://github.com/Sella-GH/AzzyBot/issues/new/choose).
- Report a vulnerability privately, as the [security policy](https://github.com/Sella-GH/AzzyBot/blob/main/SECURITY.md) describes.

## Built with

- [.NET](https://github.com/dotnet/runtime) and C#.
- [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus), the Discord library.
- [Lavalink](https://github.com/lavalink-devs/Lavalink), the server that plays the audio, and its client [Lavalink4NET](https://github.com/angelobreuer/Lavalink4NET).
- [PostgreSQL](https://www.postgresql.org/) with [Entity Framework Core](https://github.com/dotnet/efcore), the database.
- [Docker](https://www.docker.com/), which runs the bot and its services.

[Directory.Packages.props](https://github.com/Sella-GH/AzzyBot/blob/main/Directory.Packages.props) lists every package.

## Licence

Distributed under the AGPL-3.0 licence.
See [LICENSE](https://github.com/Sella-GH/AzzyBot/blob/main/LICENSE) for the full text.

## Credits

AzzyBot is written and maintained by [Sella-GH](https://github.com/Sella-GH).
Thanks to [CurtWoodman](https://github.com/CurtWoodman).

[![Contributors](https://contrib.rocks/image?repo=Sella-GH/AzzyBot)](https://github.com/Sella-GH/AzzyBot/graphs/contributors)

Made with [contrib.rocks](https://contrib.rocks).
