---
title: Labels of AzzyBot
type: reference
summary: The labels for the parts of the bot and the further labels of this repository, with what each one is for and who applies it.
audience: [agent, human]
covers: [.github/dependabot.yml]
last_reviewed: 2026-12-27
status: current
---

# Labels of AzzyBot

This page lists the labels of the bot, next to the rules for [issues and labels](../000-handbook/020-issues-and-labels.md).

## Parts of the bot

| Label | For | Applied by |
|---|---|---|
| `area-bot` | The bot itself in [src/AzzyBot.Bot](../../src/AzzyBot.Bot): commands, services and what a user sees on Discord | Hand |
| `area-core` | The core library in [src/AzzyBot.Core](../../src/AzzyBot.Core) | Hand |
| `area-database` | The database, its entities and migrations in [src/AzzyBot.Data](../../src/AzzyBot.Data) | Hand |
| `area-docker` | The Dockerfiles, the compose files and the images | The update bot for base images, hand |
| `area-music-streaming` | Music streaming and Lavalink | Hand |

## Further labels

| Label | For | Applied by |
|---|---|---|
| `breaking-change` | A change that breaks the configuration of a user | Hand |
| `refactoring` | A change of the structure that keeps the behaviour | Hand |
| `backport` | A fix that is carried to an older release | Hand |
| `response-needed` | An issue that waits for more information | Hand |
| `upstream-discord` | A problem that Discord causes | Hand |
| `upstream-dsp` | A problem that DSharpPlus causes | Hand |
| `upstream-lavalink` | A problem that Lavalink causes | Hand |
| `upstream-l4n` | A problem that Lavalink4NET causes | Hand |

The labels that GitHub creates in every new repository exist too.
An issue says what it is with its type, so these labels are not needed for that.
