## Unreleased
### Breaking changes
- The bot does not start while `ServerId`, `ErrorChannelId` or `NotificationChannelId` is 0, and names the setting. Until now a bot without a notification channel sent the notices about new versions to the system channel of your home server
- The Docker Compose file holds no password for the database any more, so do this for an existing installation, in this order:
  1. Create the file `AzzyBot/Secrets/database-password.txt` next to `docker-compose.yml` with the password that your database has now, which is `thisIsAzzyB0!P@ssw0rd` if you never changed it. The database reads this file only while it holds no data, so another password there changes nothing
  2. Enter the same password as `Password` under `DatabaseSettings` in `AzzyBot/Settings/AzzyBotSettings-Docker.json`
  3. Write `CURRENT_UID=1000:1000` into a file `.env` next to `docker-compose.yml`, with the numbers that `id -u` and `id -g` print. If you never set `CURRENT_UID` before, also run `sudo chown -R "$(id -u):$(id -g)" AzzyBot`, because the bot ran as another user until now
  4. Copy the new `docker-compose.yml` into the same folder, enter your own changes again, such as the addresses in `ALLOWED_PRIVATE_ADDRESSES`, and run `docker compose up -d`
- Everybody can read the old default password, so change yours with `docker exec -it AzzyBot-Db psql -U azzybot -d azzybot -c '\password azzybot'`, which asks for the new one twice, then enter the new one in both files and run `docker compose restart AzzyBot`
- The bot has no default password for the database, also without Docker, so it does not start until `Password` under `DatabaseSettings` holds yours
- `docker-compose.dev.yml` holds only what differs from `docker-compose.yml`, so give Docker Compose both: `docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d`
- The program in the Docker images is called `AzzyBot` instead of `AzzyBot-Docker`, so change your own `entrypoint` or `docker exec` commands that name it
- A bot that you run without Docker reads its `Settings` and `Certificates` folders and writes its `Logs` folder next to the program, no longer in the folder from which you start it
- A server and a station number of an instance are stored once. If your database holds a second entry, the first start keeps one and deletes the other with its settings, so make a backup of the database before the update. Of two stations with the same number it keeps the one that had it first, as far as the database shows, and you can add the other one again

### General
- Upgraded to .NET 11
- The documentation has moved from the GitHub wiki to <https://azzybot.github.sellara.dev>
- The Docker images are also available on GitHub as `ghcr.io/sella-gh/azzybot`
- Every release has version tags that you can pin, such as `X.Y.Z`, `X.Y` or `X`, each also with `-alpine`
- The images of the newest release are built again every week, so its tags hold the latest fixes of their base images
- The Docker Compose file gives each container only the rights that it needs, starts the bot once the database accepts connections and gives the bot 40 seconds to stop

### Improvements
- The startup wait for the database no longer blocks a thread
- A shutdown stops the running work of the bot, while a message or song request that is under way is still finished and recorded
- Invalid settings are now detected before the database is migrated or any startup job runs
- Unreachable servers are detected faster because connection attempts now time out after 5 seconds
- Rate limited requests now respect the `Retry-After` header of the server (up to 60 seconds) and downloads are retried as well
- The bot is ready sooner after a start when it is on many servers
- The `debug` commands, which only a Debug build has, run only for administrators
- The bot shows dates in British English, such as 16/12/2026
- The song history command reads a date with the day first, so 03/04/2026 is 3 April, and a date such as 2026-12-16 still works
- The log files and the console write their times in ISO 8601 with the offset of the time zone
- The bot shows its name as `AzzyBot` instead of the name of one of its parts
- A log file that holds 9 MB goes on in a further one of the same day, and after 30 files of a day the oldest one makes room
- A line break or another control character in a text from outside no longer starts a line of its own in a log file: the bot replaces it with a space and indents the lines of an error
- The bot no longer waits for a console that cannot keep up: the console then misses a line, while the log file keeps it
- The bot counts every 6to4 address (`2002::/16`) as not public, also one that holds a public IPv4 address, so it connects to such a host only when `AllowedPrivateHosts` lists it

### Fixes
- The files of a playlist export are named after the id and the short name of each playlist
- Commands for admins and DJs suggest values only to members who may run them
- The command `azuracast stop-station` stops the music only when it plays that station, not one whose name starts the same
- The name of an uploaded file can no longer point to a folder outside of the temporary folder or the configured upload path
- The file change check and the file upload work again for AzuraCast files without an album, genre or ISRC
- Errors while reading AzuraCast responses now log the actual cause instead of a misleading error message
- Adding a station lists the AzuraCast stations again when a station has no song request threshold set
- The bot keeps waiting for the database at startup instead of crashing after about a minute when the database is not reachable yet
- Errors that stop the bot are logged again instead of being hidden behind a follow-up error
- Stopping the bot (for example with `docker stop`) no longer ends in a crash with exit code 139
- The IPv6 address lookup is no longer skipped when the IPv4 lookup fails
- The release archive now holds the empty folders for backups, certificates, logs and AzuraCast files
- The Docker images start without a mounted `Logs` folder
- The Docker images use the locale `en_GB.UTF-8` instead of one that does not exist
- The names of downloaded AzuraCast logs use the 24-hour clock
- The command `config modify-azuracast-station` also answers when you change the number of a station, and then checks the files under the new number
- The now playing messages also work at the very start of a song or when its length is unknown, and the marker stays on the progress bar when a song runs longer than expected
- The now playing message of a live stream shows since when the stream is live instead of a wrong date
- The AzuraCast hardware stats also work on servers with many processor cores, and say how many cores they leave out
- The command `azuracast export-playlists` speaks of one playlist when you export one
- A command that you lack the role for names the role to contact instead of showing `{0}` or not answering at all
- The `azuracast`, `dj` and `music` commands now say that the AzuraCast module is not activated on a server that has not added AzuraCast
- The mount suggestions also work for a station that has HLS switched on but no HLS mount
- The message about a wrong stream address in the settings names the setting `StreamUrl`
- The address of an instance is treated like an API key when a command is refused or fails: only you see the answer, and the error report says only that it was set
- The password of the client certificate for the database, `SslPassword`, is used as you write it in the settings
- The report about an answer of AzuraCast that the bot cannot read names the endpoint and no longer holds the answer itself
- The address of an AzuraCast instance is stored without a user name and password, only with its scheme, host and port
- The option `remove-old` of `dj switch-playlist` says that it defaults to No
- A request whose answer is larger than 256 MB fails like other failed requests
- `player play` works with the shipped Lavalink settings, which had SoundCloud switched off. For an existing installation, set `soundcloud: true` in `AzzyBot/Modules/MusicStreaming/Files/application.yml` and run `docker compose restart AzzyBot-Ms`
- The new setting `LavalinkUseTls` connects to a Lavalink server over HTTPS, and it is off unless you switch it on
- Temporary files are also deleted when a command or a report fails
- The files of a report or a notice that the bot sends to a channel stay within the size limit of Discord together
- `music upload-files` accepts an extension in capitals, such as `.MP3`, and removes invisible characters from the file name
- `player play` and `player play-mount` play at the volume that you choose, and at the saved one when you choose none
- The suggestions of an option that depends on a station stay empty until you choose the station
- `core force-channel-permissions-check` checks the server where you run it. Until now it checked the home server of the bot
- `player streaming-nowplaying-embed` is only for administrators of the server, the instance admins, and the admins and DJs of a station of the server
- The messages about the legal terms name the command `/legals accept-legals` correctly
- An AzuraCast installation is checked once after it was added and after its address or administrator API key was changed, also with the status check switched off
- With the status check switched off, an installation that counts as offline is asked every 15 minutes whether it is back, and also when somebody uses a command that needs it. Your outages channel gets one message when it is back. The new options `server-status-while-offline` and `server-status-on-command` of `config modify-azuracast-checks` switch each of the two off
- `config get-settings` lists the stations also while the instance is offline, and says that it is offline. A station whose name the bot cannot read is listed with its number
- The suggestions for mounts, playlists and logs notice when the instance is offline
- Commands and suggestions speak of a missing permission only when AzuraCast refuses the key. When AzuraCast does not find something or receives too many requests, or a file is too large for the server, the message says so
- An upload of a song no longer ends with an error after AzuraCast already took the file, only because the name of the station could not be read
- The log names every host that the bot refused to connect to, not only the first 25, which your notification channel still gets
- The outage message of an instance says when the bot does not connect to it because its address is not public
- The bot does not start when `AllowedPrivateHosts` is a single name without square brackets, instead of ignoring it
- A refused command also gets an answer while the bot reconnects to Discord and when the server has no AzuraCast instance anymore
- A notice about an unused server goes to its owner when the bot cannot write to the admin channel, and the bot no longer leaves a server that no notice reached
- The data of a server that the bot left is removed completely or not at all, also when the database fails in the middle
- One of the roles that a command asks for is enough. Until now only the instance admins got through
  - The DJ role of a station opens the `dj` commands for that station
  - The admin role of a station opens the same commands and the `azuracast` and `config` commands for that station, if Discord shows them to the member. By default it shows them to administrators only
  - The number of a station can only be changed by the instance admins
- `config add-azuracast-station` and `config modify-azuracast-station` refuse a station number that is already taken or below 1
- `config add-azuracast` says when it added nothing, because the server already has an AzuraCast installation
- `dj skip-song` skips one song when several DJs use it at the same moment. When a skip fails, the 30 seconds until the next one count too
- `azuracast get-station-logs` and `get-system-logs` say that a log does not exist when its name is not in the list
- A command whose check runs into an error says that an unexpected error occurred, and the bot reports the error
- `@everyone` can no longer be chosen as the admin role of the bot, an instance or a station, or as a DJ role
- The hardware statistics of the bot no longer count memory that the system can release as used
- `music upload-files` asks for the Discord permission Attach Files in the upload channel, and its answer names the permission when you lack it
- The bot also starts when Discord does not give it the list of its servers, and writes the error to its log

## 2.11.4 - 2027-01-02
### Before you update
- Copy the whole block of the service `AzzyBot-Ms` from `docker-compose.yml` into your own file again, enter your own changes again, such as the addresses in `ALLOWED_PRIVATE_ADDRESSES`, and run `docker compose up -d`. The block now uses a reserved MAC address, which makes it stricter

### Fixes
Please update, and copy the block as described above.
- The bot in the Alpine image no longer crashes with exit code 139 when it opens two connections to the database at the same time
- A station whose now playing message fails no longer stops the messages of the other stations
- An error while the bot joins or leaves a server, such as an owner who takes no direct messages, no longer stops the steps after it and is reported in the error channel
- A song with a very long title, or without a title and artist, no longer takes away all the song suggestions, and every long name in the suggestions is shortened
- The command `dj delete-song-request` gets the number of a suggested request as a number
- The buttons of `legals accept-legals` and `config reset-settings` answer the click, so Discord no longer shows it as failed
- The check of the API keys reports an endpoint only when AzuraCast refuses the key. An endpoint that fails for another reason, such as an error of the server, is only written to the log
- The check of the API keys also covers the endpoint for AzuraCast updates while the update check is switched on, and the files of a station while its file change check is switched on
- A file that is too big for Discord, such as a log, a playlist export or a song list, gets an answer that says so, and the now playing message comes without an artwork that is too big
- The `player` commands name the permissions that the bot misses, and say so when the bot may not connect to the voice channel
- An address that you enter without `http://` or `https://` gets `https://`, and an address with another scheme such as `ftp://` gets an answer that says so instead of an unexpected error
- The command `core help` says when a command is only for administrators or does not exist instead of reporting an unexpected error
- The commands `azuracast station-nowplaying-embed` and `player streaming-nowplaying-embed` offer only channels that can hold messages
- `azuracast force-cache-refresh` without a station says that it refreshes every station with the file change check switched on, and that you can select another station in the command
- An error before the first connection to Discord is written to the log with its cause
- Deleting a station or an AzuraCast instance works before the bot has created its folder `Modules/AzuraCast/Files`
- `dj switch-playlist` and `music get-songs-in-playlist` say when a playlist does not exist, and `dj switch-playlist` then leaves all the other playlists as they are
- When AzuraCast refuses the API key during a command, the notice reaches your notification channel instead of ending in an unexpected error

## 2.11.3 - 2026-12-28
### Before you update
- Copy the whole block of the service `AzzyBot-Ms` from `docker-compose.yml` into your own file. Without it the bot works, but only the link itself is checked and not where it leads
  - If your AzuraCast installation has a private address, add its IP address to `ALLOWED_PRIVATE_ADDRESSES` in this block, otherwise `player play-mount` finds no music
  - If Lavalink finds no names after the update, add the IP address of your DNS server there too. This happens when that address is private, with Docker 27 or older or when you set the DNS server for the container yourself
- `player play` and `player play-mount` play a link with a private address only if `AllowedPrivateHosts` lists the host. Every member who can use `player play` can then open that host

### Fixes
Please update. Up to 2.11.2:
- Members who can use `player play` could lead Lavalink to addresses in the network of the bot
- After the bot resumed its connection to Discord, it sent no outage notices, error reports or other messages until the next restart or new connection, and `admin change-bot-status` failed
- With Lavalink 4.3.0 the bot logged the error "Timeout must be greater than 0" each time it connected to Lavalink

### Improvements
- `music upload-files` uses only the name of the attached file, without folders
- `music now-playing` stores the cover of a song under a fixed name until it is sent

## 2.11.2 - 2026-12-28
### Before you update
- The bot connects only to AzuraCast instances with a public address, unless the new setting `AllowedPrivateHosts` lists the host. Without that it treats the instance as offline, and the log and your notification channel name the host and its address
  - Nothing to do if the name of your instance resolves to a public address, also when it runs on the same machine as the bot. `docker exec AzzyBot getent ahosts azuracast.example.com` shows the addresses
  - If you use a private address, `localhost`, a container name or a name with a private address, add this as the first line of `AzzyBotSettings` in your settings file and restart the bot. Enter no `http://` and no port:
    ```json
    "AllowedPrivateHosts": ["azuracast.lan", "192.168.1.10"],
    ```
  - List a name only if you control its DNS, otherwise list the IP address. Whoever controls the DNS can point a listed name at any address in your network
  - Every administrator of a server with your bot can use a listed host. With a proxy from `HTTP_PROXY` or `HTTPS_PROXY`, the bot checks only the address of the proxy, so list a private one
- A new address in `config modify-azuracast` needs the administrator API key in the same command, and the bot deletes the API keys of the stations. They use the administrator API key until you enter new ones

### Fixes
Please update. Up to 2.11.1:
- Administrators of a server could lead the bot to addresses in its own network and read what it found there
- `config modify-azuracast` sent the stored API keys to a new address
- Seven commands left the check for the permission Administrator to Discord: `config add-azuracast`, `config get-settings`, `config modify-core`, `config reset-settings`, `azuracast hardware-stats`, `legals accept-legals` and `core force-channel-permissions-check`. If you opened `config` to others in the integration settings of your server, `config get-settings` showed them your API keys, so create new ones
- An API key stayed in the channel when the bot refused the command, for example `config add-azuracast` before the legal terms were accepted, when the command failed, or together with a new station number. If you see such a message, delete it and create a new key
- The error reports in the error channel showed the API keys of failed commands. If others can read it, delete old reports of `config` commands and create new keys
- `config delete-azuracast-station` also deleted stations with the same number on other servers. Check your stations if the bot is on more than one server
- The daily clean-up read only the first 200 servers and deleted the settings of all others. If your bot is on more, set it up again there or restore a backup
- `config delete-azuracast` could delete the stored song lists of another server. The bot creates them again
- `azuracast export-playlists` could add playlists of another server to the archive
- When the bot found several new servers at its start, only the first one got its own welcome message
- The bot did not announce a new version when the changelog had between 4096 and 6000 characters

## 2.11.1 - 2026-06-18
### Fixes
- The music streaming over `player play-mount` works again

### Development
- Small improvements to the codebase

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02593

## 2.11.0 - 2026-06-14
### General
- Added a missing package to the docker images to fix errors regarding authentication
- Replaced CsvHelper with Sep (and a source generator) for improved performance and better csv handling
- Upgraded docker images to Ubuntu 26.04 resolute

### Additions
- Added a new command `azuracast get-station-logs`
  - This command is similar to `azuracast get-system-logs` but only shows the logs of a specific station

### Improvements
- Re-enabled HTTP/3 support after implementing several packages in the Dockerfiles
- The bot now also sends a welcome notification to the first channel it can see when it's added to a server
  - This is in addition to the DM sent to the server owner and is intended to make sure that the bot can reach the users in some way
- The command `config add-azuracast-station` was improved by adding autocomplete that displays only existing stations from the server to reduce issues
- We now log the full exception when the ChecksFailedException occurs to be able to see what the issue is

### Fixes
- A bug was fixed regarding searches in autocompletes for stations
- An `ArgumentException` could appear when you have multiple stations using the same discord roles
- More exceptions in the autocomplete handling are caught now
- The `azzy help` command autocomplete works now and shows the commands even when nothing is typed in the search field

### Development
- Abstracted all relevant services to interfaces to follow dependency inversion principles
- Added some more API model properties to `AzuraFilesModels.cs`, `AzuraSongDataModel.cs` and `AzuraStationHistoryItemModel.cs`
- Extended the command `debug webservice-tests` to show more information about the current request and response
- JSON types in `AzuraCastApiService.cs` are known at compile time instead of runtime
- Reencoded all source files to UTF-8 without BOM
- Renamed `Startup.cs` to `Program.cs` to align with .NET conventions
- Reorganized the namespaces, model names and slnx file structure to be more intuitive
- Reworked background job handling so the jobs are triggered more often instead of the direct services
- Split up the logger actions into multiple files and scope the entries to the respective classes

### Dependencies
- Added [Dameng.SepEx](https://github.com/dameng324/Dameng.SepEx) in version 0.3.0
- Added [Sep](https://github.com/nietras/Sep) in version 0.15.0
- Removed [CsvHelper](https://github.com/joshclose/csvhelper) in version 33.1.0
- Updated [.NET SDK](https://github.com/dotnet/sdk) to minimum version 10.0.109
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02590
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 10.0.9
- Updated [Microsoft.Extensions.X](https://github.com/dotnet/runtime) libraries to version 10.0.9
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.10.2
- Updated [Npgsql](https://github.com/npgsql/efcore.pg) to version 10.0.3
- Updated [Npgsql.EntityFrameworkCore.PostgreSQL](https://github.com/npgsql/efcore.pg) to version 10.0.2
- Updated [SonarAnalyzer.CSharp](https://github.com/SonarSource/sonar-dotnet) to version 10.27.0.140913

## 2.10.0 - 2026-04-21
### Improvements
- Migrated from [TagLibSharp](https://github.com/mono/taglib-sharp) to [TagLibSharp2](https://github.com/decriptor/TagLibSharp2)
- Status codes for AzuraCast instances are now better handeled

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02584
- Updated [Lavalink4NET](https://github.com/lavalink4net/Lavalink4NET) to version 4.2.1
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 10.0.7
- Updated [Microsoft.Extensions.X](https://github.com/dotnet/runtime) libraries to version 10.0.7
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.10.1
- Updated [Npgsql](https://github.com/npgsql/efcore.pg) to version 10.0.2
- Updated [SonarAnalyzer.CSharp](https://github.com/SonarSource/sonar-dotnet) to version 10.24.0.138807

## 2.9.1 - 2026-03-01
### Fixes
- Exception logs no longer create and send empty JSON files when the exception has no StackTrace

### Development
- Fixed the global.json to SDK version 10.0.103 and to use the latest patch
- Command executions are now logged with the username instead of the display name by a user

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02573
- Updated [Lavalink4NET](https://github.com/lavalink4net/Lavalink4NET) to version 4.1.1
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 10.0.3
- Updated [Microsoft.Extensions.X](https://github.com/dotnet/runtime) libraries to version 10.0.3
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.9.0
- Updated [Npgsql](https://github.com/npgsql/efcore.pg) to version 10.0.1
- Updated [Roslynator](https://github.com/dotnet/roslynator) to version 4.15.0
- Updated [SonarAnalyzer.CSharp](https://github.com/SonarSource/sonar-dotnet) to version 10.20.0.135146

## 2.9.0 - 2025-11-22
### Breaking Changes
- The migration period for the old encryption method ended!
  - All data stored with the old encryption method is now inaccessible and lost
  - If you use version 2.7.0 or lower please update to 2.8.2 and start the bot at least once to migrate your data

### General
- Updated AzzyBot and all including dependencies from Microsoft to .NET 10
- Removed the submodule from Lavalink4NET and now use the official NuGet package again

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02558
- Updated [Lavalink4NET](https://github.com/lavalink4net/Lavalink4NET) to version 4.1.0
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.7.0
- Updated [Nreco.Logging.File](https://github.com/nreco/logging) to version 1.3.1

## 2.8.2 - 2025-10-19
### Improvements
- We now check before a new AzuraCast instance is created if the provided API URL is reachable to prevent misconfigurations

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02554
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 9.0.10
- Updated [Microsoft.Extensions.X](https://github.com/dotnet/runtime) libraries to version 9.0.10

## 2.8.1 - 2025-10-12
### Fixes
- Removed the check for `/api/station/{id}` since it was making more issues than it gave value
- Some minor fixes regarding NullExceptions coming up in rare cases

## 2.8.0 - 2025-09-29
### General
- A new daily check added which notifies unused/unconfigured instances and forces the bot to leave these servers after 3 or 7 days
  - This check was added to reduce database clutter and to ensure that the bot is only used in actively managed servers
  - Maybe server counts of the public bot will go down after this but this is negligible

### Additions
- A new setting was added to specify a channel id where the bot will send a copy of its `admin send-bot-wide-message` message to
  - This setting is optional and does not break your existing setup, therefore it's not shown in the default settings.json
  - If you want to use it take a look in the [Wiki](https://github.com/Sella-GH/AzzyBot/wiki/Azzy-2.0.0-AzzyBot-Settings)

### Improvements
- Added support for https://github.com/AzuraCast/AzuraCast/pull/8150
  - For `music now-playing` this means we now download the song artwork temporarily so we can deliver it to you
- Discord Uri protocols now default to https instead of http if no protocol is specified
- Refactored internal code with some micro optimizations and hardenings around errors

### Development
- Deleted unnecessary code which is native in .NET
- Miscellaneous action improvements
- Simplified Json Source Generation

### Fixes
- Fixed an issue where the bot failed to run the AzuraCastUpdateJobs if an exception occurred
- Fixed an issue which prevented the command `azuracast force-api-permission-check` from running
- Fixed an issue which let the api permissions check run only on admin nodes
- Fixed an issue which broke the `azuracast hardware-stats` command

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02551

## 2.7.0 - 2025-09-14
### General
- Reworked the Encryption strength of the critical data stored in the database
  - We now use the AesGcm algorithm with a 256 bit key to be more future-proof since .NET 10 will deprecate AesCcm on some platforms
  - Current stored data is automatically migrated to the new algorithm upon startup for a limited amount of releases
- We now use the native produced executable instead of the .dll in docker images

### Improvements
- Dropped the self-build HttpClient handling and adapted to Microsoft.Extensions.Http
  - This should improve the performance and reliability of all http requests

### Fixes
- Fixed an issue resulting in exceptions when there was a malformed uri in the database
- Fixed a daily exception occurring when trying to check discord permissions

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02544
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 9.0.9
- Updated [Microsoft.Extensions.X](https://github.com/dotnet/runtime) libraries to version 9.0.9
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.6.0
- Updated [Roslynator](https://github.com/dotnet/roslynator) to version 4.14.0
- Updated [SonarAnalyzer.CSharp](https://github.com/SonarSource/sonar-dotnet) to version 10.15.0.120848

## 2.6.2 - 2025-07-18
### Fixes
- Another fix for the AzuraCast Update Check to make it work with the latest AzuraCast version

## 2.6.1 - 2025-07-17
### Fixes
- The AzuraCast Update Check is now able to work with the latest AzuraCast rolling release changes and does not throw a NullReferenceException anymore

### Dependencies
- Updated [SonarAnalyzer.CSharp](https://github.com/SonarSource/sonar-dotnet) to version 10.14.0.120626

## 2.6.0 - 2025-07-13
### General
- For a short while we now use a custom version of Lavalink4NET which includes a fix so we're able to update DSharpPlus to the latest version
  - This is a temporary solution until a PR with the fix gets merged

### Additions
- Added two new commands `azuracast station-nowplaying-embed` and `player streaming-nowplaying-embed`
  - These commands allow you to create a persistent embed which shows the current song playing on the AzuraCast station or the streaming player
  - The embed will automatically update each minute
  - If you leave the optional `channel` parameter empty OR the music/station stops playing the embed will be deleted
- You can now specify the used backend database version in the DatabaseSettings section of your .json file
  - This can improve the translation of code to SQL specifically for your database version
  - Be aware that this setting is hidden and if you decide to use it, enter the version like in the following example `"15.0"`

### Improvements
- Split up the maintenance jobs of the bot internals to make them more fail-safe
- Optimized some discord related code to improve performance
- Reordered and added some more info to embeds to make them more readable
- The volume parameter of the MusicStreaming commands now defaults to 50 and gets saved in the database so it's restored each reconnect
- Removed three layers of the dockerfile by combining ENV instructions

### Fixes
- Spelling mistakes were fixed
- Long running songs are now correctly shown in now playing embeds

### Development
- Deleted some (now) unused logging code
- Deleted the unused `reset` Boolean parameter in MusicStreamingService.SetVolumeAsync
- Added new non-async methods to some music streaming and AzuraCast api methods
- Added a whole new database entity for MusicStreaming

- ### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02531
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 9.0.7
- Updated [Microsoft.Extensions.Hosting](https://github.com/dotnet/runtime) to version 9.0.7

## 2.5.0 - 2025-05-25
### General
- Reduced the size of the docker image by a few MB (maybe unnoticeable)
- You are now able to connect to your database via SSL
  - Please read the [docs](https://github.com/Sella-GH/AzzyBot/wiki/) if you want to use this feature

### Dependencies
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 9.0.6
- Updated [Microsoft.Extensions.Hosting](https://github.com/dotnet/runtime) to version 9.0.6
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.5.4
- Updated [SonarAnalyzer.CSharp](https://github.com/SonarSource/sonar-dotnet) to version 10.12.0.118525
- Updated [System.Linq.Async](https://github.com/dotnet/reactive) to version 6.0.3

## 2.4.1 - 2025-06-12
### Dependencies
- Downgraded [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02499

### Fixes
- Fixed an issue where the bot is unable to join a voice channel due to implementation changes in DSharpPlus

## 2.4.0 - 2025-06-01
### Breaking Changes
- This version is only compatible with AzuraCast 0.21.0 and upwards!

### General
- Changed docker images to use Ubuntu 24.04 instead of Debian 12
  - This change was made based on referring that Ubuntu seems to be the [preferred](https://learn.microsoft.com/en-us/dotnet/core/compatibility/containers/10.0/default-images-use-ubuntu) container OS for .NET
  - Also we got a quite nice size improvement about up to 15 MB

### Improvements
- We now use Zstd compression for DSharpPlus resulting in better compression, performance and less memory usage
- Adjusted to API changes made in AzuraCast Commit PR [#7713](https://github.com/AzuraCast/AzuraCast/pull/7713)

### Development
- Moved some stuff out of dockerfiles to GitHub workflow
- Docker dev versions show stats again
- Fixed the latest-alpine docker tag

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02516
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 9.0.5
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.4.1
- Updated [SonarAnalyzer.CSharp](https://github.com/SonarSource/sonar-dotnet) to version 10.10.0.116381

## 2.3.1 - 2025-03-03
### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02461
- Updated [Lavalink4NET](https://github.com/angelobreuer/Lavalink4NET) to version 4.0.27
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 9.0.2
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.3.4
- Updated [Npgsql](https://github.com/npgsql/efcore.pg) to version 9.0.3
- Updated [Npgsql.EntityFrameworkCore.PostgreSQL](https://github.com/npgsql/efcore.pg) to version 9.0.4
- Updated [Roslynator](https://github.com/dotnet/roslynator) to version 4.13.1
- Updated [SonarAnalyzer.CSharp](https://github.com/SonarSource/sonar-dotnet) to version 10.7.0.110445

### Fixes
- Checking if a song was requested already now works exactly as wanted
- Options validation now works correctly and doesn't throw exceptions anymore
- `music nowplaying` works again when you stream over Icecast instead of the integrated AzuraCast stream feature

## 2.3.0 - 2025-01-26
### General
- A new docker compose variable "LOG_LEVEL"
  - This variable allows you to set the log level of the bot
  - FORCE_DEBUG and FORCE_TRACE are now deprecated
  - Please adjust your docker-compose file accordingly

### Improvements
- Added some more logging messages
- Removed some unneeded and wrongly placed logging messages
- The AzuraCast Settings embed is now shown even when the instance is offline
  - The AzuraCast Stations embed however continues to be not shown
- When the AzuraCast instance has a self-signed SSL certificate Azzy will now warn about it
- Logfile cleaning gets triggered at startup now and works again
- Speed up `core stats info` by about 44 times by using a faster approach
- The connection to the database is now more resilient against issues with the data
- Centralized the notification of exceptions to the main server

### Fixes
- The dm addition if the global bot message was sent to a user directly is now displayed correctly

### Development
- We're now using the new ARM64 GitHub provided runners for Docker images
  - This results in a faster build time and more compact actions workflow
- Removed all manually checked references if the environment is dev/docker
  - The bot is now conditionally compiled based on preprocessor directives
- Refactored DbContext stuff to use the new `PooledDbContextFactory` pattern
  - This should finally fix the concurrency issues and make it work as intended
- Posting files to discord works now while they're being in use on other platforms than Linux

## 2.2.5 - 2025-01-25
### Dependencies
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.3.1

### Improvements
- The initial welcome message is now an embed with more info

### Fixes
- Null reference exception when the bot should join a voice channel but the requesting user isn't in one

## 2.2.4 - 2025-01-21
### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02450
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.2.0
- Updated [Npgsql.EntityFrameworkCore.PostgreSQL](https://github.com/npgsql/efcore.pg) to version 9.0.3

## 2.2.3 - 2025-01-15
### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02448
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 9.0.1
- Updated [Microsoft.Extensions.Hosting](https://github.com/dotnet/runtime) to version 9.0.1

## 2.2.2 - 2025-01-07
### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02445

### Fixes
- There won't be any update checks or database cleanups any 15 minutes anymore
- The GitHub update url to the new version now really points to the release and not the API
- File logging now shows the EventId properly instead of the event name to align with the console logging
- You can now correctly force the check to determine if AzuraCast is offline
- Some spelling mistakes were corrected
- Automatic checks getting executed correctly now when their time has come

## 2.2.1 - 2025-01-05
### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02445
- Updated [NCronJob](https://github.com/NCronJob-Dev/NCronJob) to version 4.1.0

## 2.2.0 - 2024-12-23
### BREAKING CHANGES
- The settings file structure changed and will require a migration!

### General
- Upon invitation the bot will now require acceptance of the Privacy Policy and Terms Of Service

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02439
- Updated [Roslynator](https://github.com/dotnet/roslynator) to version 4.12.10
- Updated [SonarAnalyzer.CSharp](https://github.com/SonarSource/sonar-dotnet) to version 10.4.0.108396

### Additions
#### New parameters
- `player play` and `player play-mount` gained an additional optional parameter `volume` which allows to set the volume of the player at startup
  - The volume can be set between 0 and 100
  - The default volume is 100
  - This value is only respected if the player is not playing anything

#### New commands
- `admin reset-legals` command added
  - This command is only for administrators of the bot (the main server)
  - It resets the accepted legals for every guild and requires them to reaccept
- `dj add-internal-song-request` command added
  - This command allows you to add a song quietly into the AutoDj queue
  - These kind of song requests are not logged inside AzuraCast and should be used with caution!
  - The bot however logs these kind of requests
- `legals accept-legals` command added
  - This command allows you to accept our legal terms and policies

### Improvements
- Server info embed for admins was slightly improved and fixed
- `config reset-settings` now shows a confirmation message before resetting the settings
- The exception embed was slightly improved with more details
- Improvements regarding information security
- The bot respects in all cases now when the user decides to disable local file caching
  - This means that it's not possible to retrieve information about uploaded files when the whole instance is offline
- The hardware embed now includes the amount of memory which the bot uses
- The stats embed was restructured and now includes the legal stuff (License, Privacy Policy, Terms Of Service)
- Updated the invite link so the bot now needs the "Embed Links" permission too

### Fixes
- The 15 minute cron job won't error anymore when the instance is offline
- The settings embed now gets created again when the instance is offline

### Development
- Refactored the code to use `System.Text.Json` source generator and removed `System.Reflection` calls
- Refactored the settings code to use the Options Pattern with source generation validation
- Debug code was excluded from compiling in release mode
- `.editorconfig` now default to warnings

## 2.1.2 - 2024-12-15
### Dependencies
- Updated [Npgsql](https://github.com/npgsql/npgsql) to version 9.0.2
- Updated [Npgsql.EntityFrameworkCore.PostgreSQL](https://github.com/npgsql/efcore.pg) to version 9.0.2

### Fixes
- `music get-song-history` works again
- The initial online check after creating an instance works again

## 2.1.1 - 2024-11-23
### Improvements
- The AzuraCast updater works fine now if a rolling release instance is expected to update to a stable release

## 2.1.0 - 2024-11-22
### General
- Updated to .NET 9 including all dependencies
- Dockerfile improvements to improve image size

### Dependencies
- Added [NCronJob](https://github.com/NCronJob-Dev/NCronJob) in version 3.3.8
- Added [NReco.Logging.File](https://github.com/nreco/logging) in version 1.2.2
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02423
- Updated [Lavalink4NET](https://github.com/angelobreuer/Lavalink4NET) to version 4.0.26-preview.4

### Additions
- Added a new hidden environment variable "FORCE_TRACE" to docker-compose which forces the app to trace log (not recommended for production)
  - This only works in dev mode
- Added a new environment variable "LOG_RETENTION_DAYS" to docker-compose which defines how many days the logs should be kept
  - Default is 7 days
- `config get-settings` now shows an additional value in the "station" section which shows how many times songs were requested through the bot

### Improvements
- Exception embeds now produce JSON output instead of a StackTrace.log file
- Startup logging now shows the .NET version too
- Reworked the whole file logging system
- `admin send-bot-wide-message` now allows line breaks using `\n` and includes a message if it's sent directly to the server owner
- QuickJit for loops was activated to improve performance of the bot
- Reworked background tasks to use NCronJob instead of a custom implementation
- `azuracast force-cache-refresh` parameter `station` is now optional
  - If there is no value given it will refresh the cache of all configured stations
- `azuracast stop-station` now sends a message to the connected voice channels if it's playing and was stopped
- Various enhancements were made while displaying mounts inside the autocomplete

### Fixes
- The AzuraCast station cache refresh works again
- `music now-playing` now shows the streamer artwork if a streamer is playing

## 2.0.13 - 2024-11-14
### Dependencies
- Updated [Microsoft.Extensions.Caching.Memory](https://github.com/dotnet/runtime) to version 9.0.0
- Updated [Microsoft.Extensions.Hosting](https://github.com/dotnet/runtime) to version 9.0.0
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 8.0.11
- Updated [System.Text.Json](https://github.com/dotnet/runtime) to version 9.0.0

### Improvements
- Sets the Service Lifetime of database services to `Singleton` again with the exception of the `AzzyBotDbContext` which is now `Scoped`

## 2.0.12 - 2024-11-12
### Improvements
- Removed all parameters from database relevant methods which are intended to pass `DateTimeOffset.UtcNow` values and replaced them with direct calls inside the respecting method
  - This *is* the final fix for the timer issues

## 2.0.11 - 2024-11-09
### Improvements
- Moved from `DateTime` to `DateTimeOffset` to prevent issues with time zones
  - This should now hopefully fix all the issues occurring with the timer

## 2.0.10 - 2024-11-07
### Improvements
- Reworked how the background check system works to fix issues

## 2.0.9 - 2024-11-03
### Fixes
- The bot now only checks each 12h if the discord permissions are set to prevent hitting discord rate limits

## 2.0.8 - 2024-10-27
### Dependencies
- Updated [Npgsql.EntityFrameworkCore.PostgreSQL](https://github.com/npgsql/efcore.pg) to version 8.0.10
- Updated [Roslynator](https://github.com/dotnet/roslynator) to version 4.12.9

### Improvements
- Set the database context and related services to transient to prevent issues with the database connection

## 2.0.7 - 2024-10-25
### Dependencies
- Added and updated [Microsoft.Extensions.Caching.Memory](https://github.com/dotnet/runtime) to version 8.0.1 to fix vulnerabilities

### Improvements
- `core help` now shows an additional embed telling the user how to correctly set up the bot

## 2.0.6 - 2024-10-13
### General
- Recreated docker images because of vulnerabilities

### Dependencies
- Now dependent on [Npgsql](https://github.com/npgsql/npgsql) in version 8.0.5
- Updated [Microsoft.Extensions.Hosting](https://github.com/dotnet/runtime) to version 8.0.1
- Updated [Microsoft.EntityFrameworkCore.Tools](https://github.com/dotnet/efcore) to version 8.0.10
- Updated [Npgsql.EntityFrameworkCore.PostgreSQL](https://github.com/npgsql/efcore.pg) to version 8.0.8
- Updated [Roslynator](https://github.com/dotnet/roslynator) to version 4.12.8
- Updated [System.Text.Json](https://github.com/dotnet/runtime) to version 8.0.5

### Improvements
- Tiny code changes

## 2.0.5 - 2024-09-24
### Dependencies
- Updated [Roslynator](https://github.com/dotnet/roslynator) to version 4.12.6

### Fixes
- There is no database error anymore when the bot is added to a guild. [#181](https://github.com/Sella-GH/AzzyBot/issues/181)

## 2.0.4 - 2024-09-21
### Dependencies
- Updated [Roslynator](https://github.com/dotnet/roslynator) to version 4.12.5

### Fixes
- AzuraCast Central update responses are now more reliable and don't throw exceptions anymore

## 2.0.3 - 2024-09-10
### General
- Recreation of docker images because of vulnerabilities

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02361

## 2.0.2 - 2024-09-03
### General
- Recreation of docker images because of vulnerabilities

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02360
- Updated [Lavalink4NET](https://github.com/angelobreuer/Lavalink4NET) to version 4.0.25

## 2.0.1 - 2024-08-18
### General
- `admin change-bot-status` requires activity, status and doing to be set now

### Dependencies
- Updated [DSharpPlus](https://github.com/DSharpPlus/DSharpPlus) to version 5.0.0-nightly-02356
- Updated [Lavalink4NET](https://github.com/angelobreuer/Lavalink4NET) to version 4.0.21

### Improvements
- Greatly refactored the handling of DSharpPlus related stuff
- The usual connection error message of updating AzuraCast should not be shown anymore
- `core stats hardware` now shows the latency to discord
- More internal restructuring to make the code more functional
- File logging now rotates the logs daily or when exceeding 24.9 MB file size
- Adjusted maximum upload size of `music upload-files` to 49.9 MB
- Leftover servers in database are now removed every day

### Fixes
- MusicStreaming commands exit correctly now when there is an error
- Command error handling works flawlessly again
- `admin get-joined-server` works again (and shows the server defined in `AzzyBotSettingsDocker.json` too)
- `player now-playing` doesn't throws an error when it's used while playing a mount point

## 2.0.0 - 2024-08-11
### General
- Complete rewrite of the bot using newest technologies
- Includes a database to store your settings and other important data
- New commands to manage your bot and settings
- Support for multiple servers, multiple stations and multiple users

Read the [docs](https://github.com/Sella-GH/AzzyBot/wiki/) if you need help setting the bot up.
