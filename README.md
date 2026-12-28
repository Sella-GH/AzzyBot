# AzzyBot

AzzyBot is a Discord bot that lets a community manage its [AzuraCast](https://github.com/AzuraCast/AzuraCast) stations and listen to music, without leaving Discord.

[Documentation](https://github.com/Sella-GH/AzzyBot/blob/main/docs/README.md) · [Wiki](https://github.com/Sella-GH/AzzyBot/wiki) · [Report a bug](https://github.com/Sella-GH/AzzyBot/issues/new?template=10-bug-report.yml) ·
[Request a feature](https://github.com/Sella-GH/AzzyBot/issues/new?template=20-feature-request.yml) · [Invite AzzyBot](https://discord.com/discovery/applications/1270502179936931840) · [Discord community](https://discord.gg/8j6kRAJ5AY)

[![Downloads](https://img.shields.io/github/downloads/Sella-GH/AzzyBot/total)](https://github.com/Sella-GH/AzzyBot/releases)
[![Downloads of the latest release](https://img.shields.io/github/downloads/Sella-GH/AzzyBot/latest/total)](https://github.com/Sella-GH/AzzyBot/releases/latest)
[![Docker pulls](https://img.shields.io/docker/pulls/sellagh/azzybot)](https://hub.docker.com/r/sellagh/azzybot)
[![Contributors](https://img.shields.io/github/contributors/Sella-GH/AzzyBot?color=dark-green)](https://github.com/Sella-GH/AzzyBot/graphs/contributors)
[![Issues](https://img.shields.io/github/issues/Sella-GH/AzzyBot)](https://github.com/Sella-GH/AzzyBot/issues)
[![Pull requests](https://img.shields.io/github/issues-pr/Sella-GH/AzzyBot)](https://github.com/Sella-GH/AzzyBot/pulls)
[![Licence](https://img.shields.io/badge/licence-AGPL--3.0-blue)](https://github.com/Sella-GH/AzzyBot/blob/main/LICENSE)

## About

AzzyBot is a kind of music bot for Discord, written in C# with [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus).
It is made for use with AzuraCast and does not work to its full glory without it.

### Features

The features of [AzuraCast](https://github.com/Sella-GH/AzzyBot/tree/main/src/AzzyBot.Bot/Commands/AzuraCast):

- Create, manage and work with your station directly from Discord.
- Check whether new files have been added to your station.
- Check whether the instance needs updates.
- Check whether your instance is still online or down.
- Export your playlists.
- Get the history of songs played.
- Get some technical hardware statistics about your server.
- Get the songs from inside your playlists.
- Listen to the mount points of your station in voice channels.
- Remove songs from your song request queue.
- Find and request a specific song on your station.
- See what is currently playing.
- Skip songs if you do not want to hear them.
- Start and stop your station.
- Change the current playlist.
- Update your AzuraCast instance with a single command.
- Allow users to upload files in a specific channel.
- View your AzuraCast system logs.

The features of [music streaming](https://github.com/Sella-GH/AzzyBot/blob/main/src/AzzyBot.Bot/Commands/MusicStreaming/PlayerGroup.cs):

- Listen to songs, with SoundCloud as the one provider that you can choose.
- Clear your upcoming song queue, or only one song from it.
- Get the history of played songs.
- Get the upcoming queue.
- Pause the music.
- Resume the music.
- Skip one song or several.

### State

AzzyBot is published as [releases](https://github.com/Sella-GH/AzzyBot/releases) with container images on [Docker Hub](https://hub.docker.com/r/sellagh/azzybot).
The images of `main`, and of every release from now on, are also on `ghcr.io/sella-gh/azzybot`.
The maintainer hosts the bot, so you can [invite it](https://discord.com/discovery/applications/1270502179936931840) without running one yourself.

## Get started

To run your own bot you need [Docker with Docker Compose](https://docs.docker.com/compose/), an AzuraCast instance and a Discord application with a bot token.
Download the archive of the [latest release](https://github.com/Sella-GH/AzzyBot/releases/latest), unpack it and fill in `AzzyBot/Settings/AzzyBotSettings-Docker.json`.
Choose a password for the database, enter it there as `Password` under `DatabaseSettings`, and write it into the new file `AzzyBot/Secrets/database-password.txt`.
Then write the user that the bot runs as into the file `.env`, and start the containers in that folder:

```bash
printf 'CURRENT_UID=%s:%s\n' "$(id -u)" "$(id -g)" > .env
docker compose up -d
```

The log of the bot shows the address that invites it to your server.
The [wiki](https://github.com/Sella-GH/AzzyBot/wiki) explains every step and setting.

## Contribute

Contributions of every size are welcome, from a typo to a new feature.
[CONTRIBUTING.md](https://github.com/Sella-GH/AzzyBot/blob/main/CONTRIBUTING.md) takes you from the first idea to a merged pull request, the [documentation index](https://github.com/Sella-GH/AzzyBot/blob/main/docs/README.md) lists every document, and the [code of conduct](https://github.com/Sella-GH/AzzyBot/blob/main/CODE_OF_CONDUCT.md) applies to everyone who takes part.
The [release runbook](https://github.com/Sella-GH/AzzyBot/blob/main/docs/500-operations/025-releases.md) says how a new version is published.

## Get help

- Ask a question on [Discord](https://discord.gg/8j6kRAJ5AY) or in the [discussions](https://github.com/Sella-GH/AzzyBot/discussions).
- Report a bug or suggest a feature with the [issue forms](https://github.com/Sella-GH/AzzyBot/issues/new/choose).
- Report a vulnerability privately, as the [security policy](https://github.com/Sella-GH/AzzyBot/blob/main/SECURITY.md) describes.

## Built with

- [.NET 11](https://github.com/dotnet/runtime), the platform and language of the bot.
- [AzuraCast](https://github.com/AzuraCast/AzuraCast), the radio server that the bot manages.
- [Docker](https://www.docker.com/), which runs the bot and its services.
- [Lavalink](https://github.com/lavalink-devs/Lavalink), the server that plays the audio.
- [PostgreSQL](https://www.postgresql.org/), the database.
- [Visual Studio 2026 Community](https://visualstudio.microsoft.com/downloads/), the editor.
- [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus), the Discord library.
- [Lavalink4NET](https://github.com/angelobreuer/Lavalink4NET), the client of Lavalink.
- [Entity Framework Core](https://github.com/dotnet/efcore) with [Npgsql](https://github.com/npgsql/npgsql) and its [provider](https://github.com/npgsql/efcore.pg), the access to the database.
- [Microsoft.Extensions](https://github.com/dotnet/runtime), the host, the configuration and the HTTP clients.
- [NCronJob](https://github.com/NCronJob-Dev/NCronJob), the scheduled jobs.
- [NReco.Logging.File](https://github.com/NReco/Logging), the log files.
- [Sep](https://github.com/nietras/Sep) and [Dameng.SepEx](https://github.com/dameng324/Dameng.SepEx), the export of the song history and of the songs in a playlist as CSV.
- [TagLibSharp2](https://github.com/decriptor/TagLibSharp2), the tags of uploaded files.
- [Roslynator](https://github.com/dotnet/roslynator), [SonarAnalyzer](https://github.com/SonarSource/sonar-dotnet) and [Meziantou.Analyzer](https://github.com/meziantou/Meziantou.Analyzer), the analysers of the build.

## Licence

Distributed under the AGPL-3.0 licence.
See [LICENSE](https://github.com/Sella-GH/AzzyBot/blob/main/LICENSE) for the full text.

## Credits

AzzyBot is written and maintained by [Sella-GH](https://github.com/Sella-GH).
Thanks to [CurtWoodman](https://github.com/CurtWoodman).

[![Contributors](https://contrib.rocks/image?repo=Sella-GH/AzzyBot)](https://github.com/Sella-GH/AzzyBot/graphs/contributors)

Made with [contrib.rocks](https://contrib.rocks).
