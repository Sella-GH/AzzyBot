using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.AzuraCast;
using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Choices.AzuraCast;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Bot.Enums.General;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Serialization.General;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Services.MusicStreaming;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;
using DSharpPlus.Exceptions;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Commands.AzuraCast;

[Command("azuracast")]
[RequireGuild]
[RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.Administrator])]
[ModuleActivatedCheck([AzzyModules.LegalTerms, AzzyModules.AzuraCast])]
[SuppressMessage("Maintainability", "CA1506:Avoid excessive class coupling", Justification = "A command group holds the commands of one name, and each of them brings the types of its answer (2026-12-28).")]
internal sealed class AzuraCastGroup(ILogger<AzuraCastGroup> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService, IMusicStreamingService musicStreaming, TimeProvider timeProvider, IAzuraCastLookupService lookup)
{
    private readonly ILogger<AzuraCastGroup> _logger = logger;
    private readonly IAzuraCastApiService _azuraCastApi = azuraCastApi;
    private readonly ICronJobManager _cronJobManager = cronJobManager;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IMusicStreamingService _musicStreaming = musicStreaming;
    private readonly TimeProvider _timeProvider = timeProvider;
    private readonly IAzuraCastLookupService _lookup = lookup;

    [Command("export-playlists")]
    [Description("Export all playlists from the selected AzuraCast station into a zip file.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask ExportPlaylistsAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to export the playlists.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("Choose if you want to export the playlist in M3U or PLS format.")][SlashChoiceProvider<AzuraExportPlaylistProvider>] string format,
        [Description("Select the playlist you want to export.")][SlashAutoCompleteProvider<AzuraCastPlaylistAutocomplete>] int? userPlaylist = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ExportPlaylistsCoreAsync(context, context.Guild, station, format, userPlaylist);
    }

    private async ValueTask ExportPlaylistsCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, string format, int? userPlaylist)
    {
        _logger.CommandRequested(nameof(ExportPlaylistsAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

        IEnumerable<AzuraPlaylist>? playlists = await _azuraCastApi.GetPlaylistsAsync(baseUrl, apiKey, station);
        if (playlists is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
            return;
        }

        // A folder of this call alone, so that the archive holds nothing but these playlists.
        DirectoryInfo workFolder = Directory.CreateTempSubdirectory("azzybot-export-");
        try
        {
            // The archive lies beside this folder, because it must not pack itself.
            string playlistFolder = workFolder.CreateSubdirectory("playlists").FullName;
            string fileNameStart = Path.Join(playlistFolder, string.Create(CultureInfo.InvariantCulture, $"{azuraCast.Id}-{azuraCastStation.Id}-"));
            List<string> filePaths = [];

            // Discord offers these two formats, and no other text goes into an address or a file name.
            string fileFormat = (string.Equals(format, "m3u", StringComparison.Ordinal)) ? "m3u" : "pls";
            if (userPlaylist is null)
            {
                foreach (AzuraPlaylist playlist in playlists)
                {
                    await DownloadPlaylistAsync(baseUrl, apiKey, station, playlist, fileFormat, fileNameStart, filePaths);
                }
            }
            else
            {
                AzuraPlaylist? playlist = playlists.FirstOrDefault(p => p.Id == userPlaylist);
                if (playlist is null)
                {
                    await context.EditResponseAsync(GeneralTextConstants.PlaylistNotFound);
                    return;
                }

                await DownloadPlaylistAsync(baseUrl, apiKey, station, playlist, fileFormat, fileNameStart, filePaths);
            }

            AzuraStation? azuraStation = await _azuraCastApi.GetStationAsync(baseUrl, apiKey, station);
            if (azuraStation is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
                return;
            }

            string playlistWord = (filePaths.Count is > 1) ? "Playlists" : "Playlist";
            string introduction = (filePaths.Count is > 1) ? "Here are the playlists" : "Here is your desired playlist";
            string zipFileName = string.Create(CultureInfo.InvariantCulture, $"{azuraCast.Id}-{azuraCastStation.Id}-{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss}_{playlistWord}_{fileFormat}.zip");
            string zipFilePath = Path.Join(workFolder.FullName, zipFileName);
            await ZipFile.CreateFromDirectoryAsync(playlistFolder, zipFilePath, CompressionLevel.SmallestSize, includeBaseDirectory: false);

            await using FileStream fileStream = new(zipFilePath, FileMode.Open, FileAccess.Read, FileShare.None);
            await SendZipFileAsync(context, $"{introduction} from station **{azuraStation.Name}**", zipFileName, fileStream);
        }
        finally
        {
            DeleteWorkFolder(workFolder);
        }
    }

    /// <summary>
    /// A folder that stays behind must not replace the result of the export or its exception.
    /// </summary>
    private void DeleteWorkFolder(DirectoryInfo workFolder)
    {
        try
        {
            workFolder.Delete(recursive: true);
        }
        catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
        {
            _logger.UnableToDeleteExportFolder(exception.ToString());
        }
    }

    private async Task DownloadPlaylistAsync(Uri baseUrl, string apiKey, int stationId, AzuraPlaylist playlist, string format, string fileNameStart, List<string> filePaths)
    {
        string fileName = fileNameStart + AzuraCastPlaylistFile.BuildName(playlist, format);
        filePaths.Add(fileName);
        await _azuraCastApi.DownloadPlaylistAsync(baseUrl, apiKey, stationId, playlist.Id, format, fileName);
    }

    private static async Task SendZipFileAsync(SlashCommandContext context, string message, string fileName, FileStream fileStream)
    {
        DiscordMessageBuilder builder = new();
        builder.WithContent(message).AddFile(fileName, fileStream, AddFileOptions.CloseStream);
        await context.EditResponseAsync(builder);
    }

    [Command("force-api-permission-check")]
    [Description("Force the bot to check if the entered api key has access to all required permissions.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask ForceApiPermissionCheckAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to check the api key.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int? station = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ForceApiPermissionCheckCoreAsync(context, context.Guild, station);
    }

    private async ValueTask ForceApiPermissionCheckCoreAsync(SlashCommandContext context, DiscordGuild guild, int? station)
    {
        _logger.CommandRequested(nameof(ForceApiPermissionCheckAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Checks | AzuraCastIncludes.Stations | AzuraCastIncludes.StationChecks);
        if (azuraCast is null)
            return;

        if (station is null)
        {
            _cronJobManager.RunAzuraCheckApiPermissionsJob(azuraCast);
        }
        else
        {
            AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station.Value);
            if (azuraCastStation is null)
                return;

            _cronJobManager.RunAzuraCheckApiPermissionsJob(azuraCastStation);
        }

        await context.EditResponseAsync("I initiated the permission check.\nThere won't be another message if your permissions are set correctly.");
    }

    [Command("force-cache-refresh")]
    [Description("Force the bot to refresh its local song cache for a specific station.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask ForceCacheRefreshAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to refresh the cache.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int? station = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ForceCacheRefreshCoreAsync(context, context.Guild, station);
    }

    private async ValueTask ForceCacheRefreshCoreAsync(SlashCommandContext context, DiscordGuild guild, int? station)
    {
        _logger.CommandRequested(nameof(ForceCacheRefreshAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations | AzuraCastIncludes.StationChecks | AzuraCastIncludes.Guild);
        if (azuraCast is null)
            return;

        if (station is null)
        {
            _cronJobManager.RunAzuraCheckFileChangesJob(azuraCast);
        }
        else
        {
            AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station.Value);
            if (azuraCastStation is null)
                return;

            _cronJobManager.RunAzuraCheckFileChangesJob(azuraCastStation);
        }

        await context.EditResponseAsync((station is not null)
            ? "I initiated the cache refresh for the selected station."
            : "I initiated the cache refresh for every station that has the automatic check **File Changes** enabled. To refresh another station, select it in the command.");
    }

    [Command("force-online-check")]
    [Description("Force the bot to check if the AzuraCast instance is online.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask ForceOnlineCheckAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ForceOnlineCheckCoreAsync(context, context.Guild);
    }

    private async ValueTask ForceOnlineCheckCoreAsync(SlashCommandContext context, DiscordGuild guild)
    {
        _logger.CommandRequested(nameof(ForceOnlineCheckAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Guild);
        if (azuraCast is null)
            return;

        _cronJobManager.RunAzuraStatusPingJob(azuraCast);
        await context.EditResponseAsync("I initiated the online check for the AzuraCast instance.");
    }

    [Command("force-update-check")]
    [Description("Force the bot to search for AzuraCast Updates.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask ForceUpdateCheckAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ForceUpdateCheckCoreAsync(context, context.Guild);
    }

    private async ValueTask ForceUpdateCheckCoreAsync(SlashCommandContext context, DiscordGuild guild)
    {
        _logger.CommandRequested(nameof(ForceUpdateCheckAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Checks | AzuraCastIncludes.Guild);
        if (azuraCast is null)
            return;

        _cronJobManager.RunAzuraCheckUpdatesJob(azuraCast);
        await context.EditResponseAsync("I initiated the check for AzuraCast Updates.\nThere won't be another message if there are no updates available.");
    }

    [Command("get-system-logs")]
    [Description("Get the system logs of the AzuraCast instance.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask GetSystemLogsAsync
    (
        SlashCommandContext context,
        [Description("The system log you want to see.")][SlashAutoCompleteProvider<AzuraCastSystemLogAutocomplete>] string logName
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return GetSystemLogsCoreAsync(context, context.Guild, logName);
    }

    private async ValueTask GetSystemLogsCoreAsync(SlashCommandContext context, DiscordGuild guild, string logName)
    {
        _logger.CommandRequested(nameof(GetSystemLogsAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id);
        if (azuraCast is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForInstance(azuraCast);
        AzuraSystemLogs? systemLogs = await _azuraCastApi.GetSystemLogsAsync(baseUrl, apiKey);
        if (systemLogs is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the administrative **system logs** endpoint.\n{_azuraCastApi.AzuraCastPermissionsGuide}");
            return;
        }

        if (!systemLogs.Logs.Any(log => string.Equals(log.Key, logName, StringComparison.Ordinal)))
        {
            await context.EditResponseAsync(GeneralTextConstants.LogNotFound);
            return;
        }

        AzuraSystemLog? systemLog = await _azuraCastApi.GetSystemLogAsync(baseUrl, apiKey, logName);
        if (systemLog is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.SystemLogEmpty);
            return;
        }

        string fileName = string.Create(CultureInfo.InvariantCulture, $"{azuraCast.Id}_{logName}_{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss-fffffff}.log");
        using TemporaryFolder folder = new();
        string filePath = Path.Join(folder.FullName, "system.log");
        await FileSharedUtils.WriteToFileAsync(filePath, systemLog.Content);
        await using FileStream fileStream = new(filePath, FileMode.Open, FileAccess.Read, FileShare.None);
        DiscordMessageBuilder builder = new()
        {
            Content = $"Here is the requested system log ({logName})."
        };
        builder.AddFile(fileName, fileStream, AddFileOptions.CloseStream);
        await context.EditResponseAsync(builder);
    }

    [Command("get-station-logs")]
    [Description("Get the station logs of the selected station.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask GetStationLogsAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to see the logs.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The station log you want to see.")][SlashAutoCompleteProvider<AzuraCastStationLogAutocomplete>] string logName
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return GetStationLogsCoreAsync(context, context.Guild, station, logName);
    }

    private async ValueTask GetStationLogsCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, string logName)
    {
        _logger.CommandRequested(nameof(GetStationLogsAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);
        IEnumerable<AzuraSystemLogEntry>? stationLogs = await _azuraCastApi.GetStationLogsAsync(baseUrl, apiKey, station);
        if (stationLogs is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station logs** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
            return;
        }

        if (!stationLogs.Any(log => string.Equals(log.Key, logName, StringComparison.Ordinal)))
        {
            await context.EditResponseAsync(GeneralTextConstants.LogNotFound);
            return;
        }

        AzuraSystemLog? stationLog = await _azuraCastApi.GetStationLogAsync(baseUrl, apiKey, station, logName);
        if (stationLog is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.StationLogEmpty);
            return;
        }

        string fileName = string.Create(CultureInfo.InvariantCulture, $"{azuraCast.Id}-{azuraCastStation.Id}-{azuraCastStation.StationId}_{logName}_{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss-fffffff}.log");
        using TemporaryFolder folder = new();
        string filePath = Path.Join(folder.FullName, "station.log");
        await FileSharedUtils.WriteToFileAsync(filePath, stationLog.Content);
        await using FileStream fileStream = new(filePath, FileMode.Open, FileAccess.Read, FileShare.None);
        DiscordMessageBuilder builder = new()
        {
            Content = $"Here is the requested station log ({logName})."
        };
        builder.AddFile(fileName, fileStream, AddFileOptions.CloseStream);
        await context.EditResponseAsync(builder);
    }

    [Command("hardware-stats")]
    [Description("Get the hardware stats of the running server.")]
    [DiscordAdministratorCheck]
    [AzuraCastOnlineCheck]
    public ValueTask GetHardwareStatsAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return GetHardwareStatsCoreAsync(context, context.Guild);
    }

    private async ValueTask GetHardwareStatsCoreAsync(SlashCommandContext context, DiscordGuild guild)
    {
        _logger.CommandRequested(nameof(GetHardwareStatsAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id);
        if (azuraCast is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForInstance(azuraCast);

        AzuraHardwareStats? hardwareStats = await _azuraCastApi.GetHardwareStatsAsync(baseUrl, apiKey);
        if (hardwareStats is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **administrative server stats** endpoint.\n{_azuraCastApi.AzuraCastPermissionsGuide}");
            return;
        }

        DiscordEmbed embed = AzuraCastInstanceEmbeds.BuildAzuraCastHardwareStatsEmbed(hardwareStats);

        await context.EditResponseAsync(embed);
    }

    [Command("start-station")]
    [Description("Start the selected station.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask StartStationAsync
    (
        SlashCommandContext context,
        [Description("The station you want to start.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return StartStationCoreAsync(context, context.Guild, station);
    }

    private async ValueTask StartStationCoreAsync(SlashCommandContext context, DiscordGuild guild, int station)
    {
        _logger.CommandRequested(nameof(StartStationAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

        await _azuraCastApi.StartStationAsync(baseUrl, apiKey, station, context);

        AzuraStation? azuraStation = await _azuraCastApi.GetStationAsync(baseUrl, apiKey, station);
        if (azuraStation is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **administrative station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
            return;
        }

        await context.FollowupAsync($"I started the station **{azuraStation.Name}**.");
    }

    [Command("station-nowplaying-embed")]
    [Description("Configure the channel where the now playing embed should be sent. Leave empty to remove it.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask SetStationNowPlayingEmbedAsync
    (
        SlashCommandContext context,
        [Description("The station you want to set the now playing embed for.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The channel where the now playing embed should be sent.")] DiscordChannel? channel = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return SetStationNowPlayingEmbedCoreAsync(context, context.Guild, station, channel);
    }

    private async ValueTask SetStationNowPlayingEmbedCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, DiscordChannel? channel)
    {
        _logger.CommandRequested(nameof(SetStationNowPlayingEmbedAsync), context.User.Username);

        string response = string.Empty;
        if (channel is null)
        {
            AzuraCastStationPreferencesEntity? preferences = await _dbActions.ReadAzuraCastStationPreferencesAsync(guild.Id, station);
            if (preferences is null)
            {
                response = GeneralTextConstants.StationNotFound;
            }
            else if (preferences.NowPlayingEmbedChannelId is 0)
            {
                response = "There is no now playing channel set for this station.";
            }
            else
            {
                DiscordChannel? currentChannel = await _botService.GetDiscordChannelAsync(preferences.NowPlayingEmbedChannelId);
                if (currentChannel is null)
                {
                    response = "The currently set now playing channel does not exist anymore.";
                }
                else
                {
                    DiscordMessage? currentMessage = await currentChannel.GetMessageAsync(preferences.NowPlayingEmbedMessageId);
                    if (currentMessage is not null)
                    {
                        try
                        {
                            await currentMessage.DeleteAsync();
                        }
                        catch (NotFoundException)
                        {
                            response = "The currently set now playing message for this station does not exist anymore.";
                        }
                    }
                }
            }
        }

        await _dbActions.UpdateAzuraCastStationPreferencesAsync(guild.Id, station, nowPlayingEmbedChannelId: channel?.Id ?? 0, nowPlayingEmbedMessageId: 0);

        if (string.IsNullOrEmpty(response))
        {
            response = (channel is null)
                ? "I removed the now playing embed message and the configuration for the channel of this station."
                : $"I set the now playing embed channel to **{channel.Mention}** for this station.";
        }

        await context.EditResponseAsync(response);
    }

    [Command("stop-station")]
    [Description("Stop the selected station.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask StopStationAsync
    (
        SlashCommandContext context,
        [Description("The station you want to stop.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return StopStationCoreAsync(context, context.Guild, station);
    }

    private async ValueTask StopStationCoreAsync(SlashCommandContext context, DiscordGuild guild, int station)
    {
        _logger.CommandRequested(nameof(StopStationAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);
        AzuraStation? azuraStation = await _azuraCastApi.GetStationAsync(baseUrl, apiKey, station);
        if (azuraStation is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **administrative station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
            return;
        }

        string stoppingMessage = $"I stopped the station **{azuraStation.Name}**.";

        if (await _musicStreaming.CheckIfPlayedMusicIsStationAsync(context, $"{Crypto.Decrypt(azuraCast.BaseUrl)}/listen/{azuraStation.Shortcode}"))
        {
            await _musicStreaming.StopMusicAsync(context);

            DiscordMember? bot = await _botService.GetDiscordMemberAsync(guild.Id);
            if (bot?.VoiceState?.ChannelId is not null && await bot.VoiceState.GetChannelAsync() is DiscordChannel botChannel)
                await botChannel.SendMessageAsync(GeneralTextConstants.VoiceStationStopped);

            await context.EditResponseAsync(GeneralTextConstants.StationUsersDisconnected);
            await Task.Delay(TimeSpan.FromSeconds(30), _timeProvider);
        }

        await _azuraCastApi.StopStationAsync(baseUrl, apiKey, station);

        DiscordMessage? message = await context.GetResponseAsync();
        if (message is not null)
        {
            await context.FollowupAsync(stoppingMessage);
        }
        else
        {
            await context.EditResponseAsync(stoppingMessage);
        }
    }

    [Command("toggle-song-requests")]
    [Description("Enable or disable song requests for the selected station.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask ToggleSongRequestsAsync
    (
        SlashCommandContext context,
        [Description("The station you want to toggle song requests for.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ToggleSongRequestsCoreAsync(context, context.Guild, station);
    }

    private async ValueTask ToggleSongRequestsCoreAsync(SlashCommandContext context, DiscordGuild guild, int station)
    {
        _logger.CommandRequested(nameof(ToggleSongRequestsAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

        AzuraAdminStationConfig? stationConfig = await _azuraCastApi.GetStationAdminConfigAsync(baseUrl, apiKey, station);
        if (stationConfig is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **administrative station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
            return;
        }

        stationConfig.EnableRequests = !stationConfig.EnableRequests;
        await _azuraCastApi.ModifyStationAdminConfigAsync(baseUrl, apiKey, station, stationConfig);

        await context.EditResponseAsync($"I {FormattingSharedUtils.GetReadableBool(stationConfig.EnableRequests, ReadableBools.EnabledDisabled, LetterCase.Lower)} song requests for station **{stationConfig.Name}**.");
    }

    [Command("update-instance")]
    [Description("Update the AzuraCast instance to the latest version.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.InstanceAdminGroup])]
    [AzuraCastOnlineCheck]
    public ValueTask UpdateInstanceAsync(SlashCommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return UpdateInstanceCoreAsync(context, context.Guild);
    }

    private async ValueTask UpdateInstanceCoreAsync(SlashCommandContext context, DiscordGuild guild)
    {
        _logger.CommandRequested(nameof(UpdateInstanceAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id);
        if (azuraCast is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForInstance(azuraCast);

        string? body = await _azuraCastApi.GetUpdatesAsync(baseUrl, apiKey);
        if (string.IsNullOrEmpty(body))
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **administrative updates** endpoint.\n{_azuraCastApi.AzuraCastPermissionsGuide}");
            return;
        }

        AzuraUpdate? update = null;
        try
        {
            update = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraUpdate);
        }
        catch (JsonException exception)
        {
            AzuraUpdateError? updateError = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraUpdateError) ?? throw new InvalidOperationException($"The answer of the updates endpoint is neither an {nameof(AzuraUpdate)} nor an {nameof(AzuraUpdateError)}.", exception);
            await context.EditResponseAsync(GeneralTextConstants.InstanceUpdateError);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"Failed to check for updates: {updateError.FormattedMessage}");
            return;
        }

        if (update is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **administrative updates** endpoint.\n{_azuraCastApi.AzuraCastPermissionsGuide}");
            return;
        }

        if (!update.NeedsReleaseUpdate && !update.NeedsRollingUpdate)
        {
            await context.EditResponseAsync(GeneralTextConstants.InstanceUpToDate);
            return;
        }

        await context.EditResponseAsync("I initiated the update for the AzuraCast instance. Please wait a little until it restarts.");

        await _azuraCastApi.UpdateInstanceAsync(baseUrl, apiKey);

        await context.FollowupAsync("The update was successful. Your instance is fully ready again.");
    }
}
