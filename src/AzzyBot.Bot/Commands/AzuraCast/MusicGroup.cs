using System;
using System.Collections.Generic;
using System.ComponentModel;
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
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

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
public sealed class MusicGroup(ILogger<MusicGroup> logger, IAzuraCastApiService azuraCast, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService, IWebRequestService webRequest)
{
    private readonly ILogger<MusicGroup> _logger = logger;
    private readonly IAzuraCastApiService _azuraCast = azuraCast;
    private readonly ICronJobManager _cronJobManager = cronJobManager;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IWebRequestService _webRequest = webRequest;

    [Command("get-song-history")]
    [Description("Get the song history of the selected station.")]
    public async ValueTask GetSongHistoryAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to see the song history.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The date of which you want to see the song history in the format DD/MM/YYYY.")] string? date = null
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild);

        _logger.CommandRequested(nameof(GetSongHistoryAsync), context.User.Username);

        DateTimeOffset dateTime;
        if (date is null)
        {
            dateTime = new(DateTime.Today);
        }
        else if (!DateTimeOffset.TryParse(date, CultureConstants.UserText, out dateTime))
        {
            await context.EditResponseAsync(GeneralTextConstants.DateFormatInvalid);
            return;
        }

        AzuraCastEntity? ac = await _dbActions.ReadAzuraCastAsync(context.Guild.Id, loadStations: true);
        if (ac is null)
        {
            _logger.DatabaseAzuraCastNotFound(context.Guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? acStation = ac.Stations.FirstOrDefault(s => s.StationId == station);
        if (acStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(context.Guild.Id, ac.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        Uri baseUrl = new(Crypto.Decrypt(ac.BaseUrl));
        string apiKey = (!string.IsNullOrEmpty(acStation.ApiKey))
            ? Crypto.Decrypt(acStation.ApiKey)
            : Crypto.Decrypt(ac.AdminApiKey);

        string dateString = dateTime.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        string dateStringFile = dateTime.ToString("yyyy-MM-dd_HH-mm-ss-fffffff", CultureInfo.InvariantCulture);
        string dateText = dateTime.ToString("d", CultureConstants.UserText);

        IEnumerable<AzuraStationHistoryItemModel>? history = await _azuraCast.GetStationHistoryAsync(baseUrl, apiKey, station, dateTime, dateTime.AddDays(1));
        if (history is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(ac.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **reports** endpoint on station {station}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
            return;
        }

        if (!history.Any())
        {
            await context.EditResponseAsync($"There is no song history for **{dateText}**.");
            return;
        }

        AzuraStationModel? azuraStation = await _azuraCast.GetStationAsync(baseUrl, apiKey, station);
        if (azuraStation is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(ac.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** endpoint on station {station}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
            return;
        }

        IEnumerable<AzuraStationHistoryExportModel> exportHistory = [.. history
            .Select(h => new AzuraStationHistoryExportModel()
            {
                Date = dateString,
                PlayedAt = DateTimeOffset.FromUnixTimeSeconds(h.PlayedAt),
                Title = h.Song.Title,
                Artist = h.Song.Artist,
                Album = h.Song.Album,
                Length = h.Song.Length,
                SongRequest = h.IsRequest,
                Streamer = h.Streamer,
                Playlist = h.Playlist
            })
            .Reverse()];

        string fileName = string.Create(CultureInfo.InvariantCulture, $"{ac.GuildId}-{ac.Id}-{acStation.Id}-{acStation.StationId}_SongHistory_{dateStringFile}.csv");
        string filePath = FileSharedUtils.CreateCsvFile(exportHistory, fileName);
        await using FileStream fileStream = new(filePath, FileMode.Open, FileAccess.Read, FileShare.None);
        DiscordMessageBuilder builder = new();
        builder.WithContent($"Here is the song history for station **{azuraStation.Name}** on **{dateText}**.");
        builder.AddFile(fileName, fileStream, AddFileOptions.CloseStream);
        await context.EditResponseAsync(builder);

        FileSharedUtils.DeleteFile(filePath);
    }

    [Command("get-songs-in-playlist")]
    [Description("Get all songs in the selected playlist.")]
    public async ValueTask GetSongsInPlaylistAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to see the songs in the playlist.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The playlist you want to see the songs from.")][SlashAutoCompleteProvider<AzuraCastPlaylistAutocomplete>] int playlistId
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild);

        _logger.CommandRequested(nameof(GetSongsInPlaylistAsync), context.User.Username);

        AzuraCastEntity? ac = await _dbActions.ReadAzuraCastAsync(context.Guild.Id, loadStations: true);
        if (ac is null)
        {
            _logger.DatabaseAzuraCastNotFound(context.Guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? acStation = ac.Stations.FirstOrDefault(s => s.StationId == station);
        if (acStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(context.Guild.Id, ac.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        Uri baseUrl = new(Crypto.Decrypt(ac.BaseUrl));
        string apiKey = (!string.IsNullOrEmpty(acStation.ApiKey))
            ? Crypto.Decrypt(acStation.ApiKey)
            : Crypto.Decrypt(ac.AdminApiKey);

        AzuraPlaylistModel? playlist;
        try
        {
            playlist = await _azuraCast.GetPlaylistAsync(baseUrl, apiKey, station, playlistId);
            if (playlist is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
                await _botService.SendMessageAsync(ac.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station {station}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
                return;
            }
        }
        catch (HttpRequestException)
        {
            await context.EditResponseAsync(GeneralTextConstants.PlaylistNotFound);
            return;
        }

        IEnumerable<AzuraSongBasicDataModel>? songs = await _azuraCast.GetSongsInPlaylistAsync(baseUrl, apiKey, station, playlist);
        if (songs is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(ac.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station {station}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
            return;
        }

        if (!songs.Any())
        {
            await context.EditResponseAsync(GeneralTextConstants.PlaylistEmpty);
            return;
        }

        string fileName = string.Create(CultureInfo.InvariantCulture, $"{ac.GuildId}-{ac.Id}-{acStation.Id}-{acStation.StationId}_PlaylistSongs_{playlist.ShortName}.csv");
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
    public async ValueTask GetNowPlayingAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to see what's played.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild);

        _logger.CommandRequested(nameof(GetNowPlayingAsync), context.User.Username);

        AzuraCastEntity? ac = await _dbActions.ReadAzuraCastAsync(context.Guild.Id, loadStations: true, loadStationPrefs: true);
        if (ac is null)
        {
            _logger.DatabaseAzuraCastNotFound(context.Guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? acStation = ac.Stations.FirstOrDefault(s => s.StationId == station);
        if (acStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(context.Guild.Id, ac.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        string apiKey = (!string.IsNullOrEmpty(acStation.ApiKey))
            ? Crypto.Decrypt(acStation.ApiKey)
            : Crypto.Decrypt(ac.AdminApiKey);

        Uri baseUrl = new(Crypto.Decrypt(ac.BaseUrl));

        AzuraNowPlayingDataModel? nowPlaying;
        try
        {
            nowPlaying = await _azuraCast.GetNowPlayingAsync(baseUrl, apiKey, station)
                ?? throw new HttpRequestException("NowPlaying is null.");
        }
        catch (Exception ex) when (ex is HttpRequestException or InvalidOperationException)
        {
            await context.EditResponseAsync(GeneralTextConstants.StationOffline);
            return;
        }

        string? playlistName = null;
        if (acStation.Preferences.ShowPlaylistInNowPlaying)
        {
            IEnumerable<AzuraPlaylistModel>? playlist = await _azuraCast.GetPlaylistsAsync(baseUrl, apiKey, station);
            if (playlist is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
                await _botService.SendMessageAsync(ac.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station {station}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
                return;
            }

            playlistName = playlist.Where(p => string.Equals(p.Name, nowPlaying.NowPlaying.Playlist, StringComparison.OrdinalIgnoreCase)).Select(static p => p.Name).FirstOrDefault();
        }

        DiscordMessageBuilder builder = new();
        DiscordEmbed embed;
        if (nowPlaying.Station.IsPublic)
        {
            embed = EmbedBuilder.BuildAzuraCastMusicNowPlayingEmbed(nowPlaying, playlistName);
            builder.AddEmbed(embed);
            await context.EditResponseAsync(builder);

            return;
        }

        string artUri = nowPlaying.NowPlaying.Song.Art;
        int artPos = artUri.LastIndexOf('/', StringComparison.Ordinal) + 1;
        string artId = artUri[artPos..];

        // Create and then replace the file path, because we don't know if it's only .jpg or else.
        string filePath = Path.Combine(Path.GetTempPath(), string.Create(CultureInfo.InvariantCulture, $"{DateTimeOffset.Now:yyyy-MM-dd_HH-mm-ss-fffffff}_{ac.GuildId}-{ac.Id}-{acStation.Id}_{artId}"));
        filePath = await _azuraCast.DownloadSongArtworkAsync(new(artUri), apiKey, filePath);

        int filePos = filePath.LastIndexOf('.', StringComparison.Ordinal) + 1;
        string fileType = filePath[filePos..];
        string fileName = $"{artId}.{fileType}";

        FileStream artStream = new(filePath, FileMode.Open, FileAccess.Read, FileShare.None);
        builder.AddFile(fileName, artStream);

        // Also replace it in the embed to get the right file name.
        nowPlaying.NowPlaying.Song.Art = $"attachment://{fileName}";
        embed = EmbedBuilder.BuildAzuraCastMusicNowPlayingEmbed(nowPlaying, playlistName);
        builder.AddEmbed(embed);

        await context.EditResponseAsync(builder);

        await artStream.DisposeAsync();
        FileSharedUtils.DeleteFile(filePath);
    }

    [Command("search-song")]
    [Description("Search for a song on the selected station.")]
    [AzuraCastDiscordChannelCheck]
    public async ValueTask SearchSongAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to search for a song.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The song you want to search for.")][SlashAutoCompleteProvider<AzuraCastRequestAutocomplete>] string song
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild);

        _logger.CommandRequested(nameof(SearchSongAsync), context.User.Username);

        AzuraCastEntity? ac = await _dbActions.ReadAzuraCastAsync(context.Guild.Id, loadStations: true, loadStationChecks: true);
        if (ac is null)
        {
            _logger.DatabaseAzuraCastNotFound(context.Guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? acStation = ac.Stations.FirstOrDefault(s => s.StationId == station);
        if (acStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(context.Guild.Id, ac.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        string apiKey = (!string.IsNullOrEmpty(acStation.ApiKey))
            ? Crypto.Decrypt(acStation.ApiKey)
            : Crypto.Decrypt(ac.AdminApiKey);

        Uri baseUrl = new(Crypto.Decrypt(ac.BaseUrl));

        AzuraAdminStationConfigModel? stationConfig = await _azuraCast.GetStationAdminConfigAsync(baseUrl, apiKey, station);
        if (stationConfig is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(ac.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **administrative station** endpoint on station {station}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
            return;
        }

        AzuraRequestModel? songRequest;
        if (stationConfig.EnableRequests)
        {
            songRequest = await _azuraCast.GetRequestableSongAsync(baseUrl, apiKey, station, song);
            if (songRequest is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.SongRequestNotFound);
                return;
            }
        }
        else
        {
            AzuraSongDataModel? songData = null;
            if (ac.IsOnline)
            {
                songData = await _azuraCast.GetSongInfoAsync(baseUrl, apiKey, acStation, online: true, songId: song);
            }
            else if (acStation.Checks.FileChanges)
            {
                songData = await _azuraCast.GetSongInfoAsync(baseUrl, apiKey, acStation, online: false, songId: song);
            }
            else
            {
                await context.EditResponseAsync(GeneralTextConstants.SongRequestOffline);
                return;
            }

            if (songData is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.SongRequestNotFound);
                return;
            }

            songRequest = new()
            {
                Song = songData,
                RequestId = songData.UniqueId
            };
        }

        bool isQueued;
        bool isRequested;
        bool isPlayed = false;

        if (stationConfig.RequestThreshold is int requestThreshold and > 0)
        {
            IEnumerable<AzuraRequestQueueItemModel>? requestsPlayed = await _azuraCast.GetStationRequestItemsAsync(baseUrl, apiKey, station, history: true);
            if (requestsPlayed is null)
            {
                await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
                await _botService.SendMessageAsync(ac.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **reports** endpoint on station {station}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
                return;
            }

            long threshold = DateTimeOffset.UtcNow.AddMinutes(-requestThreshold).ToUnixTimeSeconds();
            isPlayed = requestsPlayed.Any(r => (string.Equals(r.Track.SongId, songRequest.Song.SongId, StringComparison.OrdinalIgnoreCase) || string.Equals(r.Track.UniqueId, songRequest.Song.UniqueId, StringComparison.OrdinalIgnoreCase)) && r.Timestamp.ToUnixTimeSeconds() >= threshold);
        }

        IEnumerable<AzuraStationQueueItemDetailedModel>? stationQueue = await _azuraCast.GetStationQueueAsync(baseUrl, apiKey, station);
        IEnumerable<AzuraRequestQueueItemModel>? requestsPending = await _azuraCast.GetStationRequestItemsAsync(baseUrl, apiKey, station, history: false);
        if (stationQueue is null || requestsPending is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(ac.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **queue** endpoint on station {station}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
            return;
        }

        isQueued = stationQueue.Any(q => string.Equals(q.Song.SongId, songRequest.Song.SongId, StringComparison.OrdinalIgnoreCase) && string.Equals(q.Song.UniqueId, songRequest.Song.UniqueId, StringComparison.OrdinalIgnoreCase));
        // Need to use RequestId because those are the same... dunno why.
        isRequested = requestsPending.Any(r => string.Equals(r.Track.SongId, songRequest.Song.SongId, StringComparison.OrdinalIgnoreCase) && string.Equals(r.Track.UniqueId, songRequest.RequestId, StringComparison.OrdinalIgnoreCase));

        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastMusicSearchSongEmbed(songRequest, isQueued || isRequested, isPlayed);
        if (!stationConfig.IsEnabled || !stationConfig.EnableRequests || isQueued || isRequested || isPlayed)
        {
            await context.EditResponseAsync(embed);
            return;
        }

        DiscordButtonComponent button = new(DiscordButtonStyle.Success, string.Create(CultureInfo.InvariantCulture, $"request_song_{context.User.Id}_{DateTimeOffset.Now:yyyy-MM-dd_HH-mm-ss-fffffff}"), "Request Song");
        DiscordMessageBuilder builder = new();
        builder.AddEmbed(embed);
        builder.AddActionRowComponent(button);

        DiscordMessage message = await context.EditResponseAsync(builder);
        InteractivityResult<ComponentInteractionCreatedEventArgs> result = await message.WaitForButtonAsync(context.User, TimeSpan.FromMinutes(1));
        if (!result.TimedOut)
        {
            AzuraCustomQueueItemModel queueItem = new(context.Guild.Id, baseUrl, station, songRequest.RequestId, songRequest.Song.SongId, DateTimeOffset.UtcNow);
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
    public async ValueTask UploadFilesAsync
    (
        SlashCommandContext context,
        [Description("The station you want to upload the file to.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The file you want to upload.")] DiscordAttachment file
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild);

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

        AzuraCastEntity? ac = await _dbActions.ReadAzuraCastAsync(context.Guild.Id, loadStations: true, loadStationPrefs: true);
        if (ac is null)
        {
            _logger.DatabaseAzuraCastNotFound(context.Guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? acStation = ac.Stations.FirstOrDefault(s => s.StationId == station);
        if (acStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(context.Guild.Id, ac.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        string apiKey = (!string.IsNullOrEmpty(acStation.ApiKey))
            ? Crypto.Decrypt(acStation.ApiKey)
            : Crypto.Decrypt(ac.AdminApiKey);

        Uri baseUrl = new(Crypto.Decrypt(ac.BaseUrl));

        string filePath = Path.Join(Path.GetTempPath(), string.Create(CultureInfo.InvariantCulture, $"{DateTimeOffset.Now:yyyy-MM-dd_HH-mm-ss-fffffff}_{ac.GuildId}-{ac.Id}-{acStation.Id}_{fileName}"));
        await _webRequest.DownloadAsync(new(file.Url), filePath);

        AzuraFileComplianceModel compliance = await AzuraFileChecker.FileIsCompliantAsync(filePath);
        if (!compliance.IsCompliant)
        {
            StringBuilder message = new();
            message.AppendLine("This file is not compliant with the requirements. Please fix the following issues:");
            if (!compliance.PerformerCompliance)
                message.AppendLine("- The performers tag is missing.");

            if (!compliance.TitleCompliance)
                message.AppendLine("- The title tag is missing.");

            await context.EditResponseAsync(message.ToString());
            FileSharedUtils.DeleteFile(filePath);
            return;
        }

        string uploadPath = (string.IsNullOrEmpty(acStation.Preferences.FileUploadPath))
            ? "/"
            : acStation.Preferences.FileUploadPath;

        AzuraFilesDetailedModel? uploadedFile = await _azuraCast.UploadFileAsync(baseUrl, apiKey, station, filePath, fileName, uploadPath, JsonSourceGen.Default.AzuraFilesDetailedModel);
        AzuraStationModel? azuraStation = await _azuraCast.GetStationAsync(baseUrl, apiKey, station);
        if (uploadedFile is null || azuraStation is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(ac.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **files** endpoint on station {station}.\n{_azuraCast.AzuraCastPermissionsWiki}"));
            return;
        }

        string artUrl = string.Create(CultureInfo.InvariantCulture, $"{baseUrl}/api/{AzuraCastEndpointConstants.Station}/{acStation.StationId}/{AzuraCastEndpointConstants.Art}/{uploadedFile.UniqueId}");
        DiscordEmbed embed = EmbedBuilder.BuildAzuraCastUploadFileEmbed(uploadedFile, file.FileSize, azuraStation.Name, artUrl);

        await context.EditResponseAsync(embed);

        FileSharedUtils.DeleteFile(filePath);
    }
}
