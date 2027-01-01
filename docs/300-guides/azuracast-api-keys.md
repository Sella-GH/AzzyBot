---
title: API keys
type: guide
summary: Create the account and the API keys that AzzyBot uses on your AzuraCast instance, with the permissions that each key needs.
audience: [human]
covers: [src/AzzyBot.Bot/Services/AzuraCast/AzuraCastAccess.cs, src/AzzyBot.Bot/Services/AzuraCast/AzuraCastApiService.cs]
last_reviewed: 2026-12-30
status: current
---

# API keys

AzzyBot needs one administrator API key of your [AzuraCast](https://www.azuracast.com/), and each station can have a key of its own.
A key may do what its user may do, so give the bot a user with a role that holds only what it needs.

## Create a role

In the administration of AzuraCast, create a role for the bot with these global permissions:

| Global permission | What the bot needs it for | Addresses of the API |
|---|---|---|
| View Administration Page | The hardware statistics of the server | `/api/admin/server/stats` |
| View System Logs | The system logs | `/api/admin/logs`, `/api/admin/log/<name>` |
| Administer Stations | To read and change the stations, and everything on a station that has no key of its own | `/api/admin/stations`, `/api/admin/station/<id>` |
| All Permissions | Only to look for updates of AzuraCast and to install them | `/api/admin/updates` |

Give the role All Permissions only if you want the notices about updates and `/azuracast update-instance`.
It then needs no other permission.

## Create the administrator key

1. Create a user for the bot and give it the role.
2. Sign in as that user, open the page of your account and add an API key.
3. Copy the key at once, because AzuraCast shows it only this time.
4. Enter it in Discord with [`/config add-azuracast`](set-up-your-server.md#add-your-azuracast).

> [!WARNING]
> Whoever has an API key can do everything that its user may do.
> Enter it only into the commands of the bot, and delete it in AzuraCast if somebody else has seen it.

## Create a station key

You can skip this step, because the bot uses the administrator key for every station without a key of its own.
For a station key, create a second role and a second user in the same way, and give the role these permissions on the station:

| Station permission | What the bot needs it for | Addresses of the API, each below `/api/station/<id>` |
|---|---|---|
| View Station Page | Whether the station runs | `/status` |
| View Station Reports | The song history, the listeners and the song requests | `/history`, `/listeners`, `/reports/requests` |
| View Station Logs | The logs of the station | `/logs`, `/log/<name>` |
| Manage Station Broadcasting | The queue, to skip a song and to delete song requests | `/queue`, `/backend/skip`, `/reports/requests` |
| Manage Station Media | Files, uploads and playlists | `/files`, `/playlists`, `/playlist/<id>` |
| Manage Station Mount Points | The HLS streams that `/player play-mount` offers | `/hls_streams` |

Enter the key with `/config add-azuracast-station`, or with `/config modify-azuracast-station` for a station that you have already added.

These commands also need the global permission Administer Stations for the user of the station key:

- `/azuracast start-station`, `/azuracast stop-station` and `/azuracast toggle-song-requests`
- `/music search-song`
- `/dj add-internal-song-request`

That permission covers every station, so the administrator key alone is the simpler choice when you use them.

## Check the keys

```text
/azuracast force-api-permission-check
```

The bot writes the addresses that refuse a key into your `notification-channel`, and nothing when all is well.
An address that fails for another reason, such as an error of the server, is only in the log of the bot, because it says nothing about the key.
Look them up in the tables of [Create a role](#create-a-role) and [Create a station key](#create-a-station-key) to find the missing permission.
The bot repeats this check every 12 hours by itself.
