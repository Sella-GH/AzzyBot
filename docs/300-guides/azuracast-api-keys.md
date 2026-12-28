---
title: Create the API keys of AzuraCast
type: guide
summary: Create the account and the API keys that AzzyBot uses on your AzuraCast instance, with the permissions that each key needs.
audience: [human]
covers: [src/AzzyBot.Bot/Services/AzuraCast/AzuraCastAccess.cs, src/AzzyBot.Bot/Services/AzuraCast/AzuraCastApiService.cs]
last_reviewed: 2026-12-28
status: current
---

# Create the API keys of AzuraCast

AzzyBot talks to your [AzuraCast](https://www.azuracast.com/) with one administrator API key for the instance, and with one more key for a station if you want.
An API key has the permissions of the user who creates it, so you decide them with a role.
This guide is for whoever administers the AzuraCast instance.

## Before you start

- Administrator access to your AzuraCast instance.

## Steps

### Create a role for the bot

In the administration of AzuraCast, create a role for the bot and give it these global permissions:

| Global permission | What the bot needs it for | Addresses of the API |
|---|---|---|
| View Administration Page | The hardware statistics of the server | `/api/admin/server/stats` |
| View System Logs | The system logs | `/api/admin/logs`, `/api/admin/log/<name>` |
| Administer Stations | To read and change the stations, and everything on a station that has no key of its own | `/api/admin/stations`, `/api/admin/station/<id>` |
| All Permissions | Only to look for updates of AzuraCast and to install them | `/api/admin/updates` |

Give the role All Permissions only if you want the notices about updates and `/azuracast update-instance`.
A role with All Permissions needs no other permission.

### Create a user and its API key

Create a user for the bot with this role, so that AzuraCast shows apart what the bot does.
Sign in as that user, open the page of your account and add an API key.
AzuraCast shows the key only once, so copy it now.
This is the administrator API key, which you enter with `/config add-azuracast`.

> [!WARNING]
> An API key gives everything that its user may do to whoever has it.
> Enter it only into the commands of the bot, and delete it in AzuraCast if somebody else has seen it.

### Create a key for a station

This step is optional: without a key of its own, the bot uses the administrator key for the station.
For a station key, create a second role and a second user in the same way, and give the role these permissions on the station:

| Station permission | What the bot needs it for | Addresses of the API, each below `/api/station/<id>` |
|---|---|---|
| View Station Page | Whether the station runs | `/status` |
| View Station Reports | The song history, the listeners and the song requests | `/history`, `/listeners`, `/reports/requests` |
| View Station Logs | The logs of the station | `/logs`, `/log/<name>` |
| Manage Station Broadcasting | The queue, to skip a song and to delete song requests | `/queue`, `/backend/skip`, `/reports/requests` |
| Manage Station Media | Files, uploads and playlists | `/files`, `/playlists`, `/playlist/<id>` |
| Manage Station Mount Points | The HLS streams that `/player play-mount` offers | `/hls_streams` |

Some commands also read or change the station in the administration of AzuraCast, for which the user of the key needs the global permission Administer Stations:
`/azuracast start-station`, `/azuracast stop-station`, `/azuracast toggle-song-requests`, `/music search-song` and `/dj add-internal-song-request`.
That permission covers every station, so a station without a key of its own is the simpler choice when you use these commands.

Enter a station key with `/config add-azuracast-station` or `/config modify-azuracast-station`.

## Check the result

After you have [set up your server](set-up-your-server.md), run:

```text
/azuracast force-api-permission-check
```

The bot writes which addresses a key cannot reach into the channel that you named as `notification-channel`, and nothing when every key has what it needs.
The bot also checks this by itself every 12 hours.

## Related

- [Set up the bot on your Discord server](set-up-your-server.md).
- [Use the commands](commands.md).
