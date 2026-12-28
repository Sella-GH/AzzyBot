using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.AzuraCast;
using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Bot.Enums.General;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Serialization.General;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;
using DSharpPlus.EventArgs;
using DSharpPlus.Interactivity;
using DSharpPlus.Interactivity.Extensions;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Commands.AzuraCast;

[Command("music")]
[RequireGuild]
[ModuleActivatedCheck([AzzyModules.LegalTerms, AzzyModules.AzuraCast])]
[AzuraCastOnlineCheck]
[SuppressMessage("Maintainability", "CA1506:Avoid excessive class coupling", Justification = "A command group holds the commands of one name, and each of them brings the types of its answer (2026-12-28).")]
public sealed class MusicGroup(ILogger<MusicGroup> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDiscordBotService botService, IWebRequestService webRequest, TimeProvider timeProvider, IAzuraCastLookupService lookup)
{
    private readonly ILogger<MusicGroup> _logger = logger;
    private readonly IAzuraCastApiService _azuraCastApi = azuraCastApi;
    private readonly ICronJobManager _cronJobManager = cronJobManager;
    private readonly IDiscordBotService _botService = botService;
    private readonly IWebRequestService _webRequest = webRequest;
    private readonly TimeProvider _timeProvider = timeProvider;
    private readonly IAzuraCastLookupService _lookup = lookup;

    [Command("get-song-history")]
    [Description("Get the song history of the selected station.")]
    public ValueTask GetSongHistoryAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to see the song history.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The date of which you want to see the song history in the format DD/MM/YYYY.")] string? date = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return GetSongHistoryCoreAsync(context, context.Guild, station, date);
    }

    private async ValueTask GetSongHistoryCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, string? date)
    {
        _logger.CommandRequested(nameof(GetSongHistoryAsync), context.User.Username);

        DateTimeOffset dateTime;
        if (date is null)
        {
            dateTime = new(_timeProvider.GetLocalNow().Date);
        }
        else if (!DateTimeOffset.TryParse(date, CultureConstants.UserText, out dateTime))
        {
            await context.EditResponseAsync(GeneralTextConstants.DateFormatInvalid);
            return;
        }

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

        IEnumerable<AzuraStationHistoryItem>? history = await _azuraCastApi.GetStationHistoryAsync(baseUrl, apiKey, station, dateTime, dateTime.AddDays(1));
        if (history is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **reports** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return;
        }

        if (!history.Any())
        {
            await context.EditResponseAsync($"There is no song history for **{dateTime.ToString("d", CultureConstants.UserText)}**.");
            return;
        }

        AzuraStation? azuraStation = await _azuraCastApi.GetStationAsync(baseUrl, apiKey, station);
        if (azuraStation is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return;
        }

        await SendSongHistoryAsync(context, azuraCast, azuraCastStation, azuraStation.Name, history, dateTime);
    }

    private static async Task SendSongHistoryAsync(SlashCommandContext context, AzuraCastEntity azuraCast, AzuraCastStationEntity azuraCastStation, string stationName, IEnumerable<AzuraStationHistoryItem> history, DateTimeOffset dateTime)
    {
        string dateString = dateTime.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        string dateStringFile = dateTime.ToString("yyyy-MM-dd_HH-mm-ss-fffffff", CultureInfo.InvariantCulture);
        string dateText = dateTime.ToString("d", CultureConstants.UserText);

        IEnumerable<AzuraStationHistoryExport> exportHistory = [.. history
            .Select(historyItem => new AzuraStationHistoryExport()
            {
                Date = dateString,
                PlayedAt = DateTimeOffset.FromUnixTimeSeconds(historyItem.PlayedAt),
                Title = historyItem.Song.Title,
                Artist = historyItem.Song.Artist,
                Album = historyItem.Song.Album,
                Length = historyItem.Song.Length,
                SongRequest = historyItem.IsRequest,
                Streamer = historyItem.Streamer,
                Playlist = historyItem.Playlist
            })
            .Reverse()];

        string fileName = string.Create(CultureInfo.InvariantCulture, $"{azuraCast.GuildId}-{azuraCast.Id}-{azuraCastStation.Id}-{azuraCastStation.StationId}_SongHistory_{dateStringFile}.csv");
        string filePath = FileSharedUtils.CreateCsvFile(exportHistory, fileName);
        await using FileStream fileStream = new(filePath, FileMode.Open, FileAccess.Read, FileShare.None);
        DiscordMessageBuilder builder = new();
        builder.WithContent($"Here is the song history for station **{stationName}** on **{dateText}**.");
        builder.AddFile(fileName, fileStream, AddFileOptions.CloseStream);
        await context.EditResponseAsync(builder);

        FileSharedUtils.DeleteFile(filePath);
    }

    [Command("get-songs-in-playlist")]
    [Description("Get all songs in the selected playlist.")]
    public ValueTask GetSongsInPlaylistAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to see the songs in the playlist.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The playlist you want to see the songs from.")][SlashAutoCompleteProvider<AzuraCastPlaylistAutocomplete>] int playlistId
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return GetSongsInPlaylistCoreAsync(context, context.Guild, station, playlistId);
    }

    private async ValueTask GetSongsInPlaylistCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, int playlistId)
    {
        _logger.CommandRequested(nameof(GetSongsInPlaylistAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

        AzuraPlaylist? playlist;
        try
        {
            playlist = await _azuraCastApi.GetPlaylistAsync(baseUrl, apiKey, station, playlistId);
            if (playlist is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
                return;
            }
        }
        catch (HttpRequestException)
        {
            await context.EditResponseAsync(GeneralTextConstants.PlaylistNotFound);
            return;
        }

        IEnumerable<AzuraSongBasicData>? songs = await _azuraCastApi.GetSongsInPlaylistAsync(baseUrl, apiKey, station, playlist);
        if (songs is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return;
        }

        if (!songs.Any())
        {
            await context.EditResponseAsync(GeneralTextConstants.PlaylistEmpty);
            return;
        }

        await SendSongsInPlaylistAsync(context, azuraCast, azuraCastStation, playlist, songs);
    }

    private static async Task SendSongsInPlaylistAsync(SlashCommandContext context, AzuraCastEntity azuraCast, AzuraCastStationEntity azuraCastStation, AzuraPlaylist playlist, IEnumerable<AzuraSongBasicData> songs)
    {
        string fileName = string.Create(CultureInfo.InvariantCulture, $"{azuraCast.GuildId}-{azuraCast.Id}-{azuraCastStation.Id}-{azuraCastStation.StationId}_PlaylistSongs_{playlist.ShortName}.csv");
        string filePath = FileSharedUtils.CreateCsvFile(songs, fileName);
        await using FileStream fileStream = new(filePath, FileMode.Open, FileAccess.Read, FileShare.None);
        DiscordMessageBuilder builder = new();
        builder.WithContent($"Here are the songs in playlist **{playlist.Name}**.");
        builder.AddFile(fileName, fileStream, AddFileOptions.CloseStream);
        await context.EditResponseAsync(builder);

        FileSharedUtils.DeleteFile(filePath);
    }

    [Command("now-playing")]
    [Description("Get the currently playing song on the selected station.")]
    public ValueTask GetNowPlayingAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to see what's played.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return GetNowPlayingCoreAsync(context, context.Guild, station);
    }

    private async ValueTask GetNowPlayingCoreAsync(SlashCommandContext context, DiscordGuild guild, int station)
    {
        _logger.CommandRequested(nameof(GetNowPlayingAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations | AzuraCastIncludes.StationPreferences);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

        AzuraNowPlayingData? nowPlaying;
        try
        {
            nowPlaying = await _azuraCastApi.GetNowPlayingAsync(baseUrl, apiKey, station)
                ?? throw new HttpRequestException("NowPlaying is null.");
        }
        catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException)
        {
            await context.EditResponseAsync(GeneralTextConstants.StationOffline);
            return;
        }

        string? playlistName = null;
        if (azuraCastStation.Preferences.ShowPlaylistInNowPlaying)
        {
            IEnumerable<AzuraPlaylist>? playlist = await _azuraCastApi.GetPlaylistsAsync(baseUrl, apiKey, station);
            if (playlist is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
                return;
            }

            playlistName = playlist.Where(p => string.Equals(p.Name, nowPlaying.NowPlaying.Playlist, StringComparison.OrdinalIgnoreCase)).Select(static p => p.Name).FirstOrDefault();
        }

        if (nowPlaying.Station.IsPublic)
        {
            DiscordMessageBuilder builder = new();
            DiscordEmbed embed = EmbedBuilder.BuildAzuraCastMusicNowPlayingEmbed(nowPlaying, _timeProvider.GetLocalNow(), playlistName);
            builder.AddEmbed(embed);
            await context.EditResponseAsync(builder);

            return;
        }

        await SendNowPlayingWithArtworkAsync(context, azuraCast, azuraCastStation, nowPlaying, apiKey, playlistName);
    }

    private async Task SendNowPlayingWithArtworkAsync(SlashCommandContext context, AzuraCastEntity azuraCast, AzuraCastStationEntity azuraCastStation, AzuraNowPlayingData nowPlaying, string apiKey, string? playlistName)
    {
        string artUri = nowPlaying.NowPlaying.Song.Art;
        int artIdStart = artUri.LastIndexOf('/', StringComparison.Ordinal) + 1;
        string artId = artUri[artIdStart..];

        // Create and then replace the file path, because we don't know if it's only .jpg or else.
        string filePath = Path.Combine(Path.GetTempPath(), string.Create(CultureInfo.InvariantCulture, $"{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss-fffffff}_{azuraCast.GuildId}-{azuraCast.Id}-{azuraCastStation.Id}_{artId}"));
        filePath = await _azuraCastApi.DownloadSongArtworkAsync(new(artUri), apiKey, filePath);

        int fileTypeStart = filePath.LastIndexOf('.', StringComparison.Ordinal) + 1;
        string fileType = filePath[fileTypeStart..];
        string fileName = $"{artId}.{fileType}";

        FileStream artStream = new(filePath, FileMode.Open, FileAccess.Read, FileShare.None);
        DiscordMessageBuilder builder = new();
        builder.AddFile(fileName, artStream);

        // Also replace it in the embed to get the right file name.
        nowPlaying.NowPlaying.Song.Art = $"attachment://{fileName}";
        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastMusicNowPlayingEmbed(nowPlaying, _timeProvider.GetLocalNow(), playlistName);
        builder.AddEmbed(embed);

        await context.EditResponseAsync(builder);

        await artStream.DisposeAsync();
        FileSharedUtils.DeleteFile(filePath);
    }

    [Command("search-song")]
    [Description("Search for a song on the selected station.")]
    [AzuraCastDiscordChannelCheck]
    public ValueTask SearchSongAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to search for a song.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The song you want to search for.")][SlashAutoCompleteProvider<AzuraCastRequestAutocomplete>] string song
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return SearchSongCoreAsync(context, context.Guild, station, song);
    }

    private async ValueTask SearchSongCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, string song)
    {
        _logger.CommandRequested(nameof(SearchSongAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations | AzuraCastIncludes.StationChecks);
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
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **administrative station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return;
        }

        AzuraRequest? songRequest = await FindSongAsync(context, azuraCast, azuraCastStation, stationConfig, baseUrl, apiKey, song);
        if (songRequest is null)
            return;

        SongRequestState? songState = await ReadSongStateAsync(context, azuraCast, stationConfig, songRequest, baseUrl, apiKey, station);
        if (songState is null)
            return;

        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastMusicSearchSongEmbed(songRequest, songState);
        if (!stationConfig.IsEnabled || !stationConfig.EnableRequests || songState.IsQueued || songState.IsPlayed)
        {
            await context.EditResponseAsync(embed);
            return;
        }

        await OfferSongRequestAsync(context, guild.Id, baseUrl, station, songRequest, embed);
    }

    private async Task<AzuraRequest?> FindSongAsync(SlashCommandContext context, AzuraCastEntity azuraCast, AzuraCastStationEntity azuraCastStation, AzuraAdminStationConfig stationConfig, Uri baseUrl, string apiKey, string song)
    {
        AzuraRequest? songRequest;
        if (stationConfig.EnableRequests)
        {
            songRequest = await _azuraCastApi.GetRequestableSongAsync(baseUrl, apiKey, azuraCastStation.StationId, song);
            if (songRequest is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.SongRequestNotFound);
                return null;
            }
        }
        else
        {
            AzuraSongData? songData;
            if (azuraCast.IsOnline)
            {
                songData = await _azuraCastApi.GetSongInfoAsync(baseUrl, apiKey, azuraCastStation, online: true, songId: song);
            }
            else if (azuraCastStation.Checks.FileChanges)
            {
                songData = await _azuraCastApi.GetSongInfoAsync(baseUrl, apiKey, azuraCastStation, online: false, songId: song);
            }
            else
            {
                await context.EditResponseAsync(GeneralTextConstants.SongRequestOffline);
                return null;
            }

            if (songData is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.SongRequestNotFound);
                return null;
            }

            songRequest = new()
            {
                Song = songData,
                RequestId = songData.UniqueId
            };
        }

        return songRequest;
    }

    private async Task<SongRequestState?> ReadSongStateAsync(SlashCommandContext context, AzuraCastEntity azuraCast, AzuraAdminStationConfig stationConfig, AzuraRequest songRequest, Uri baseUrl, string apiKey, int station)
    {
        bool isQueued;
        bool isRequested;
        bool isPlayed = false;

        if (stationConfig.RequestThreshold is int requestThreshold and > 0)
        {
            IEnumerable<AzuraRequestQueueItem>? requestsPlayed = await _azuraCastApi.GetStationRequestItemsAsync(baseUrl, apiKey, station, history: true);
            if (requestsPlayed is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **reports** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
                return null;
            }

            long threshold = _timeProvider.GetUtcNow().AddMinutes(-requestThreshold).ToUnixTimeSeconds();
            isPlayed = requestsPlayed.Any(r => (string.Equals(r.Track.SongId, songRequest.Song.SongId, StringComparison.OrdinalIgnoreCase) || string.Equals(r.Track.UniqueId, songRequest.Song.UniqueId, StringComparison.OrdinalIgnoreCase)) && r.Timestamp.ToUnixTimeSeconds() >= threshold);
        }

        IEnumerable<AzuraStationQueueItemDetailed>? stationQueue = await _azuraCastApi.GetStationQueueAsync(baseUrl, apiKey, station);
        IEnumerable<AzuraRequestQueueItem>? requestsPending = await _azuraCastApi.GetStationRequestItemsAsync(baseUrl, apiKey, station, history: false);
        if (stationQueue is null || requestsPending is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **queue** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return null;
        }

        isQueued = stationQueue.Any(q => string.Equals(q.Song.SongId, songRequest.Song.SongId, StringComparison.OrdinalIgnoreCase) && string.Equals(q.Song.UniqueId, songRequest.Song.UniqueId, StringComparison.OrdinalIgnoreCase));
        // Need to use RequestId because those are the same... dunno why.
        isRequested = requestsPending.Any(r => string.Equals(r.Track.SongId, songRequest.Song.SongId, StringComparison.OrdinalIgnoreCase) && string.Equals(r.Track.UniqueId, songRequest.RequestId, StringComparison.OrdinalIgnoreCase));

        return new() { IsQueued = isQueued || isRequested, IsPlayed = isPlayed };
    }

    private async Task OfferSongRequestAsync(SlashCommandContext context, ulong guildId, Uri baseUrl, int station, AzuraRequest songRequest, DiscordEmbed embed)
    {
        DiscordButtonComponent button = new(DiscordButtonStyle.Success, string.Create(CultureInfo.InvariantCulture, $"request_song_{context.User.Id}_{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss-fffffff}"), "Request Song");
        DiscordMessageBuilder builder = new();
        builder.AddEmbed(embed);
        builder.AddActionRowComponent(button);

        DiscordMessage message = await context.EditResponseAsync(builder);
        InteractivityResult<ComponentInteractionCreatedEventArgs> result = await message.WaitForButtonAsync(context.User, TimeSpan.FromMinutes(1));
        if (!result.TimedOut)
        {
            AzuraCustomQueueItem queueItem = new(guildId, baseUrl, station, songRequest.RequestId, songRequest.Song.SongId, _timeProvider.GetUtcNow());
            _cronJobManager.RunAzuraRequestJob(queueItem);

            DiscordInteractionResponseBuilder interaction = new()
            {
                Content = GeneralTextConstants.SongRequestQueued
            };
            await result.Result.Interaction.CreateResponseAsync(DiscordInteractionResponseType.ChannelMessageWithSource, interaction);
            await context.EditResponseAsync(embed);

            return;
        }

        await context.EditResponseAsync(embed);
    }

    [Command("upload-files")]
    [Description("Upload a file to the selected station.")]
    [RequirePermissions(botPermissions: [], userPermissions: [DiscordPermission.AttachFiles])]
    [AzuraCastFeatureCheck(AzuraCastFeatures.FileUploading)]
    [AzuraCastDiscordChannelCheck]
    public ValueTask UploadFilesAsync
    (
        SlashCommandContext context,
        [Description("The station you want to upload the file to.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The file you want to upload.")] DiscordAttachment file
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return UploadFilesCoreAsync(context, context.Guild, station, file);
    }

    private async ValueTask UploadFilesCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, DiscordAttachment file)
    {
        _logger.CommandRequested(nameof(UploadFilesAsync), context.User.Username);

        if (file is null || string.IsNullOrWhiteSpace(file.FileName) || string.IsNullOrWhiteSpace(file.Url))
        {
            await context.EditResponseAsync(GeneralTextConstants.FileNotFound);
            return;
        }

        // The name comes from the user, so drop any directory parts.
        string fileName = Path.GetFileName(file.FileName);
        if (string.IsNullOrWhiteSpace(fileName))
        {
            await context.EditResponseAsync(GeneralTextConstants.FileNotFound);
            return;
        }

        if (file.FileSize is > FileSizeConstants.AzuraFileSize)
        {
            await context.EditResponseAsync(GeneralTextConstants.FileTooBig);
            return;
        }

        string[] allowedTypes = [".aac", ".flac", ".m4a", ".mp3", ".ogg", ".opus", ".wav"];
        if (!allowedTypes.Contains(Path.GetExtension(fileName)))
        {
            await context.EditResponseAsync($"The file type is not allowed. Please upload a file with the following extensions: {string.Join(", ", allowedTypes)}");
            return;
        }

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations | AzuraCastIncludes.StationPreferences);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

        string filePath = Path.Join(Path.GetTempPath(), string.Create(CultureInfo.InvariantCulture, $"{_timeProvider.GetLocalNow():yyyy-MM-dd_HH-mm-ss-fffffff}_{azuraCast.GuildId}-{azuraCast.Id}-{azuraCastStation.Id}_{fileName}"));
        await _webRequest.DownloadAsync(new(file.Url), filePath);

        AzuraFileCompliance compliance = await AzuraFileChecker.FileIsCompliantAsync(filePath);
        if (!compliance.IsCompliant)
        {
            await context.EditResponseAsync(DescribeMissingTags(compliance));
            FileSharedUtils.DeleteFile(filePath);
            return;
        }

        await UploadCheckedFileAsync(context, azuraCast, azuraCastStation, baseUrl, apiKey, filePath, fileName, file.FileSize);
    }

    private static string DescribeMissingTags(AzuraFileCompliance compliance)
    {
        StringBuilder message = new();
        message.AppendLine("This file is not compliant with the requirements. Please fix the following issues:");
        if (!compliance.PerformerCompliance)
            message.AppendLine("- The performers tag is missing.");

        if (!compliance.TitleCompliance)
            message.AppendLine("- The title tag is missing.");

        return message.ToString();
    }

    private async Task UploadCheckedFileAsync(SlashCommandContext context, AzuraCastEntity azuraCast, AzuraCastStationEntity azuraCastStation, Uri baseUrl, string apiKey, string filePath, string fileName, int fileSize)
    {
        string uploadPath = (string.IsNullOrEmpty(azuraCastStation.Preferences.FileUploadPath))
            ? "/"
            : azuraCastStation.Preferences.FileUploadPath;

        AzuraFileDetails? uploadedFile = await _azuraCastApi.UploadFileAsync(baseUrl, apiKey, azuraCastStation.StationId, filePath, fileName, uploadPath, JsonSourceGen.Default.AzuraFileDetails);
        AzuraStation? azuraStation = await _azuraCastApi.GetStationAsync(baseUrl, apiKey, azuraCastStation.StationId);
        if (uploadedFile is null || azuraStation is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **files** endpoint on station {azuraCastStation.StationId}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return;
        }

        string artUrl = string.Create(CultureInfo.InvariantCulture, $"{baseUrl}/api/{AzuraCastEndpointConstants.Station}/{azuraCastStation.StationId}/{AzuraCastEndpointConstants.Art}/{uploadedFile.UniqueId}");
        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastUploadFileEmbed(uploadedFile, fileSize, azuraStation.Name, artUrl);

        await context.EditResponseAsync(embed);

        FileSharedUtils.DeleteFile(filePath);
    }
}
