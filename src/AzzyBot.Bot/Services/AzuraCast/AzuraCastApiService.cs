using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization.Metadata;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Serialization.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;

using DSharpPlus.Commands.Processors.SlashCommands;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Services.AzuraCast;

public sealed class AzuraCastApiService(ILogger<AzuraCastApiService> logger, IDiscordBotService botService, IWebRequestService webService) : IAzuraCastApiService
{
    private readonly ILogger<AzuraCastApiService> _logger = logger;
    private readonly IDiscordBotService _botService = botService;
    private readonly IWebRequestService _webService = webService;

    public string AzuraCastPermissionsWiki { get; } = "Please review your [permissions](https://github.com/Sella-GH/AzzyBot/wiki/AzuraCast-API-Key-required-permissions) set.";
    public string FilePath { get; } = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "Modules", "AzuraCast", "Files");

    private static Dictionary<string, string> CreateHeader(string apiKey)
        => new(1, StringComparer.Ordinal)
        {
            ["X-API-Key"] = apiKey
        };

    private static bool MatchesOptionalFilter(string? filter, string? value)
        => filter is null || string.Equals(value, filter, StringComparison.OrdinalIgnoreCase);

    public async Task CheckForApiPermissionsAsync(AzuraCastEntity azuraCast)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);

        IEnumerable<Task> tasks = azuraCast.Stations
            .Select(CheckForStationApiPermissionsAsync)
            .Prepend(CheckForAdminApiPermissionsAsync(azuraCast));

        await Task.WhenAll(tasks);
    }

    public async Task CheckForApiPermissionsAsync(AzuraCastStationEntity station)
    {
        ArgumentNullException.ThrowIfNull(station);

        await CheckForStationApiPermissionsAsync(station);
    }

    private async Task CheckForAdminApiPermissionsAsync(AzuraCastEntity azuraCast)
    {
        Uri baseUrl = new(Crypto.Decrypt(azuraCast.BaseUrl));
        // No slash before "api", because the text of the Uri already ends with one.
        string apiUrl = $"{baseUrl}api";
        string adminApiKey = Crypto.Decrypt(azuraCast.AdminApiKey);
        List<Uri> apis =
        [
            with(4),
            new($"{apiUrl}/{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Logs}"),
            new($"{apiUrl}/{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Server}/{AzuraCastEndpointConstants.Stats}"),
            new($"{apiUrl}/{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Stations}")
        ];

        if (azuraCast.Checks.Updates)
            apis.Add(new($"{apiUrl}/{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Updates}"));

        IReadOnlyList<string> missing = await ExecuteApiPermissionCheckAsync(apis, adminApiKey);
        if (missing.Count is 0)
            return;

        StringBuilder builder = new();
        builder.AppendLine("I can't access the following administrative endpoints:");
        foreach (string api in missing)
        {
            builder.AppendLine(api);
        }

        builder.AppendLine(AzuraCastPermissionsWiki);

        await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, builder.ToString());
    }

    private async Task CheckForStationApiPermissionsAsync(AzuraCastStationEntity station)
    {
        Uri baseUrl = new(Crypto.Decrypt(station.AzuraCast.BaseUrl));
        // No slash before "api", because the text of the Uri already ends with one.
        string apiUrl = $"{baseUrl}api";
        int stationId = station.StationId;
        string adminApiKey = Crypto.Decrypt(station.AzuraCast.AdminApiKey);
        AzuraAdminStationConfigModel? config = await GetStationAdminConfigAsync(baseUrl, adminApiKey, stationId);
        if (config is null)
            return;

        List<Uri> apis =
        [
            with(7),
            new(string.Create(CultureInfo.InvariantCulture, $"{apiUrl}/{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.History}")),
            new(string.Create(CultureInfo.InvariantCulture, $"{apiUrl}/{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlists}")),
            new(string.Create(CultureInfo.InvariantCulture, $"{apiUrl}/{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Queue}")),
            new(string.Create(CultureInfo.InvariantCulture, $"{apiUrl}/{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Status}")),
            new(string.Create(CultureInfo.InvariantCulture, $"{apiUrl}/{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Logs}"))
        ];

        if (config.EnableRequests)
            apis.Add(new(string.Create(CultureInfo.InvariantCulture, $"{apiUrl}/{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Reports}/{AzuraCastEndpointConstants.Requests}")));

        if (station.Checks.FileChanges)
            apis.Add(new(string.Create(CultureInfo.InvariantCulture, $"{apiUrl}/{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}")));

        string apiKey = (!string.IsNullOrEmpty(station.ApiKey)) ? Crypto.Decrypt(station.ApiKey) : adminApiKey;
        IReadOnlyList<string> missing = await ExecuteApiPermissionCheckAsync(apis, apiKey);
        if (missing.Count is 0)
            return;

        StringBuilder builder = new();
        builder.AppendLine(CultureConstants.UserText, $"I can't access the following endpoints for station **{config.Name}**:");
        foreach (string api in missing)
        {
            builder.AppendLine(api);
        }

        builder.AppendLine(AzuraCastPermissionsWiki);

        await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, builder.ToString());
    }

    private async Task<IReadOnlyList<string>> ExecuteApiPermissionCheckAsync(List<Uri> apis, string apiKey)
    {
        ArgumentNullException.ThrowIfNull(apis);
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(apis.Count);

        IReadOnlyList<bool> checks = await _webService.CheckForApiPermissionsAsync(apis, CreateHeader(apiKey));
        List<string> missing = [with(apis.Count)];
        for (int i = 0; i < checks.Count; i++)
        {
            if (!checks[i])
                missing.Add(apis[i].AbsolutePath);
        }

        return missing;
    }

    private async Task DeleteToApiAsync(Uri baseUrl, string endpoint, Dictionary<string, string>? headers = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        Uri uri = new($"{baseUrl}api/{endpoint}");
        try
        {
            await _webService.DeleteAsync(uri, headers);
        }
        catch (HttpRequestException ex)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Delete} to API, url: {uri}.", ex);
        }
    }

    private async Task<string?> GetFromApiAsync(Uri baseUrl, string endpoint, Dictionary<string, string>? headers = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        Uri url = new($"{baseUrl}api/{endpoint}");
        try
        {
            return await _webService.GetWebAsync(url, headers, acceptJson: true);
        }
        catch (HttpRequestException ex)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Get} from API, url: {url}.", ex);
        }
    }

    private async Task<T?> GetFromApiAsync<T>(Uri baseUrl, string endpoint, JsonTypeInfo<T> jsonType, Dictionary<string, string>? headers = null, bool noLogging = false)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        Uri uri = new($"{baseUrl}api/{endpoint}");
        string? body = await _webService.GetWebAsync(uri, headers, acceptJson: true, noLogging: noLogging);
        if (body is null)
            return default;

        if (typeof(T) == typeof(string) && body is T stringBody)
            return stringBody;

        try
        {
            return JsonSerializer.Deserialize(body, jsonType);
        }
        catch (JsonException jsonEx)
        {
            AzuraErrorModel? error;
            try
            {
                error = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraErrorModel);
                if (error is not null && error.Code is not 0)
                {
                    await _botService.LogExceptionAsync(new InvalidOperationException($"API returned an error: {error.Message}"), DateTimeOffset.Now);
                    return default;
                }
            }
            catch (JsonException)
            {
                // The body is no error model either, so report the original deserialisation failure.
                throw new InvalidOperationException($"Failed to deserialise body: {body}.", jsonEx);
            }

            throw new InvalidOperationException($"Failed to deserialise body: {body}.", jsonEx);
        }
    }

    private async Task<IEnumerable<T>?> GetFromApiListAsync<T>(Uri baseUrl, string endpoint, JsonTypeInfo<IEnumerable<T>> jsonType, Dictionary<string, string>? headers = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        string? body = await GetFromApiAsync(baseUrl, endpoint, headers);
        if (body is null)
            return default;

        try
        {
            return JsonSerializer.Deserialize(body, jsonType);
        }
        catch (JsonException jsonEx)
        {
            AzuraErrorModel? error;
            try
            {
                error = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraErrorModel);
                if (error is not null)
                {
                    await _botService.LogExceptionAsync(new InvalidOperationException($"API returned an error: {error.Message}"), DateTimeOffset.Now);
                    return default;
                }
            }
            catch (JsonException)
            {
                // The body is no error model either, so report the original deserialisation failure.
                throw new InvalidOperationException($"Failed to deserialise body: {body}.", jsonEx);
            }

            throw new InvalidOperationException($"Failed to deserialise body: {body}.", jsonEx);
        }
    }

    private string GetLocalFile(int guildId, int azuraCastId, int databaseId, int stationId)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(databaseId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        IEnumerable<string> files = FileSharedUtils.GetFilesInDirectory(FilePath);
        string fileName = string.Create(CultureInfo.InvariantCulture, $"{guildId}-{azuraCastId}-{databaseId}-{stationId}-files.json");

        return files.FirstOrDefault(f => f.Contains(fileName, StringComparison.OrdinalIgnoreCase)) ?? string.Empty;
    }

    private async Task PostToApiAsync(Uri baseUrl, string endpoint, string? content = null, Dictionary<string, string>? headers = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        Uri uri = new($"{baseUrl}api/{endpoint}");
        try
        {
            await _webService.PostWebAsync(uri, content, headers);
        }
        catch (HttpRequestException ex)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Post} to API, url: {uri}.", ex);
        }
    }

    private async Task PutToApiAsync(Uri baseUrl, string endpoint, string? content = null, Dictionary<string, string>? headers = null, bool ignoreException = false)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        Uri uri = new($"{baseUrl}api/{endpoint}");
        try
        {
            await _webService.PutWebAsync(uri, content, headers);
        }
        catch (HttpRequestException ex)
        {
            if (ignoreException)
                return;

            throw new InvalidOperationException($"Failed {HttpMethod.Put} to API, url: {uri}.", ex);
        }
    }

    private async Task<string?> UploadToApiAsync(Uri baseUrl, string endpoint, string file, string fileName, string filePath, Dictionary<string, string>? headers = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);
        ArgumentException.ThrowIfNullOrWhiteSpace(fileName);
        ArgumentException.ThrowIfNullOrWhiteSpace(filePath);

        Uri uri = new($"{baseUrl}api/{endpoint}");
        try
        {
            return await _webService.UploadAsync(uri, file, fileName, filePath, headers, acceptJson: true);
        }
        catch (HttpRequestException ex)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Post} to API, url: {uri}.", ex);
        }
    }

    public async Task DeleteStationSongRequestAsync(Uri baseUrl, string apiKey, int stationId, int requestId = 0)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string target = (requestId is 0)
            ? AzuraCastEndpointConstants.Clear
            : requestId.ToString(CultureInfo.InvariantCulture);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Reports}/{AzuraCastEndpointConstants.Requests}/{target}");

        if (requestId is 0)
        {
            await PostToApiAsync(baseUrl, endpoint, headers: CreateHeader(apiKey));
        }
        else
        {
            await DeleteToApiAsync(baseUrl, endpoint, CreateHeader(apiKey));
        }
    }

    public async Task DownloadPlaylistAsync(Uri url, string apiKey, string downloadPath)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentException.ThrowIfNullOrWhiteSpace(downloadPath);

        await _webService.DownloadAsync(url, downloadPath, CreateHeader(apiKey), acceptJson: true);
    }

    public async Task<string> DownloadSongArtworkAsync(Uri url, string apiKey, string downloadPath)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentException.ThrowIfNullOrWhiteSpace(downloadPath);

        return await _webService.DownloadAsync(url, downloadPath, CreateHeader(apiKey), acceptImage: true);
    }

    public async Task<IEnumerable<AzuraFilesModel>> GetFilesLocalAsync(int guildId, int azuraCastId, int databaseId, int stationId)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(azuraCastId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(databaseId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string file = GetLocalFile(guildId, azuraCastId, databaseId, stationId);
        if (string.IsNullOrEmpty(file))
        {
            _logger.LocalFileNotFound(stationId, databaseId, azuraCastId, guildId);
            return [];
        }

        string content = await FileSharedUtils.GetFileContentAsync(file);
        if (string.IsNullOrEmpty(content))
        {
            _logger.LocalFileContentNotFound(stationId, databaseId, azuraCastId, guildId);
            return [];
        }

        try
        {
            return JsonSerializer.Deserialize(content, JsonSourceGen.Default.IEnumerableAzuraFilesModel)
                ?? throw new InvalidOperationException($"Could not deserialise content: {content}.");
        }
        catch (JsonException ex)
        {
            throw new InvalidOperationException($"Failed to deserialise content: {content}.", ex);
        }
    }

    public async Task<IEnumerable<AzuraFilesModel>?> GetFilesOnlineBasicAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraFilesModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraFilesDetailedModel>?> GetFilesOnlineDetailedAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraFilesDetailedModel, CreateHeader(apiKey));
    }

    public async Task<AzuraHardwareStatsModel?> GetHardwareStatsAsync(Uri baseUrl, string apiKey)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        const string Endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Server}/{AzuraCastEndpointConstants.Stats}";
        AzuraHardwareStatsModel? stats = await GetFromApiAsync(baseUrl, Endpoint, JsonSourceGen.Default.AzuraHardwareStatsModel, CreateHeader(apiKey));
        if (stats is null)
            return null;

        stats.Ping = await _webService.GetPingAsync(baseUrl);

        return stats;
    }

    public async Task<AzuraStatusModel?> GetInstanceStatusAsync(Uri baseUrl)
    {
        const string Endpoint = AzuraCastEndpointConstants.Status;

        return await GetFromApiAsync(baseUrl, Endpoint, JsonSourceGen.Default.AzuraStatusModel, noLogging: true);
    }

    public async Task<AzuraNowPlayingDataModel?> GetNowPlayingAsync(Uri baseUrl, string apiKey, int stationId, bool noLogging = false)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.NowPlaying}/{stationId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraNowPlayingDataModel, CreateHeader(apiKey), noLogging);
    }

    public async Task<AzuraPlaylistModel?> GetPlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlist}/{playlistId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraPlaylistModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraPlaylistModel>?> GetPlaylistsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlists}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraPlaylistModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraPlaylistModel>?> GetPlaylistsWithRequestsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        IEnumerable<AzuraPlaylistModel>? playlists = await GetPlaylistsAsync(baseUrl, apiKey, stationId);

        return playlists?.Where(static p => p.IncludeInRequests);
    }

    public async Task<AzuraRequestModel?> GetRequestableSongAsync(Uri baseUrl, string apiKey, int stationId, string? songId = null, string? name = null, string? artist = null, string? album = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        IEnumerable<AzuraRequestModel>? songs = await GetRequestableSongsAsync(baseUrl, apiKey, stationId);

        return songs?.FirstOrDefault(s =>
            MatchesOptionalFilter(songId, s.Song.SongId) &&
            MatchesOptionalFilter(name, s.Song.Title) &&
            MatchesOptionalFilter(artist, s.Song.Artist) &&
            MatchesOptionalFilter(album, s.Song.Album));
    }

    public async Task<IEnumerable<AzuraRequestModel>?> GetRequestableSongsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Requests}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraRequestModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraSongBasicDataModel>?> GetSongsInPlaylistAsync(Uri baseUrl, string apiKey, int stationId, AzuraPlaylistModel playlist)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentNullException.ThrowIfNull(playlist);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}/{AzuraCastFilterConstants.List}?{AzuraCastFilterConstants.SearchPhrase}={AzuraCastFilterConstants.Playlist}:{playlist.ShortName}");

        IEnumerable<AzuraMediaItemModel>? songs = await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraMediaItemModel, CreateHeader(apiKey));

        return songs?.Select(static s => new AzuraSongBasicDataModel()
        {
            Title = s.Media.Title,
            Artist = s.Media.Artist,
            Album = s.Media.Album,
            Length = s.Media.Length
        });
    }

    public async Task<AzuraSongDataModel?> GetSongInfoAsync(Uri baseUrl, string apiKey, AzuraCastStationEntity station, bool online, string? uniqueId = null, string? songId = null, string? name = null, string? artist = null, string? album = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentNullException.ThrowIfNull(station);

        IEnumerable<AzuraFilesModel>? songs = (online)
            ? await GetFilesOnlineBasicAsync(baseUrl, apiKey, station.StationId)
            : await GetFilesLocalAsync(station.AzuraCast.GuildId, station.AzuraCastId, station.Id, station.StationId);

        if (songs is null)
            return null;

        AzuraFilesModel? song = songs.FirstOrDefault(s =>
            MatchesOptionalFilter(uniqueId, s.UniqueId) &&
            MatchesOptionalFilter(songId, s.SongId) &&
            MatchesOptionalFilter(name, s.Title) &&
            MatchesOptionalFilter(artist, s.Artist) &&
            MatchesOptionalFilter(album, s.Album)) ??
            throw new InvalidOperationException($"Song {name} not found.");

        return new()
        {
            UniqueId = song.UniqueId,
            SongId = song.SongId,
            Length = song.Length,
            Album = song.Album ?? string.Empty,
            Artist = song.Artist,
            Title = song.Title,
            Text = $"{song.Title} - {song.Artist}",
            Art = string.Create(CultureInfo.InvariantCulture, $"{baseUrl}api/{AzuraCastEndpointConstants.Station}/{station.StationId}/{AzuraCastEndpointConstants.Art}/{song.UniqueId}"
)
        };
    }

    public async Task<AzuraStationModel?> GetStationAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraStationModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraAdminStationConfigModel>?> GetStationsAdminConfigAsync(Uri baseUrl, string apiKey)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Stations}";

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraAdminStationConfigModel, CreateHeader(apiKey));
    }

    public async Task<AzuraAdminStationConfigModel?> GetStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraAdminStationConfigModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraStationHistoryItemModel>?> GetStationHistoryAsync(Uri baseUrl, string apiKey, int stationId, DateTimeOffset startHistory, DateTimeOffset endHistory)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.History}?{AzuraCastFilterConstants.Start}={startHistory:yyyy-MM-dd}&{AzuraCastFilterConstants.End}={endHistory:yyyy-MM-dd}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraStationHistoryItemModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraStationListenerModel>?> GetStationListenersAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Listeners}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraStationListenerModel, CreateHeader(apiKey));
    }

    public async Task<AzuraSystemLogModel?> GetStationLogAsync(Uri baseUrl, string apiKey, int stationId, string logName)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(logName);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Log}/{logName}");

        try
        {
            return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraSystemLogModel, CreateHeader(apiKey));
        }
        catch (HttpRequestException)
        {
            return null;
        }
    }

    public async Task<IEnumerable<AzuraSystemLogEntryModel>?> GetStationLogsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Logs}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraSystemLogEntryModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraHlsMountModel>?> GetStationHlsMountPointsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.HlsStreams}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraHlsMountModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraStationQueueItemDetailedModel>?> GetStationQueueAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Queue}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraStationQueueItemDetailedModel, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraRequestQueueItemModel>?> GetStationRequestItemsAsync(Uri baseUrl, string apiKey, int stationId, bool history)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = (history)
            ? string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Reports}/{AzuraCastEndpointConstants.Requests}?{AzuraCastFilterConstants.Type}={AzuraCastFilterConstants.History}"
)
            : string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Reports}/{AzuraCastEndpointConstants.Requests}?{AzuraCastFilterConstants.Type}={AzuraCastFilterConstants.Pending}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraRequestQueueItemModel, CreateHeader(apiKey));
    }

    public async Task<AzuraSystemLogModel?> GetSystemLogAsync(Uri baseUrl, string apiKey, string logName)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentException.ThrowIfNullOrWhiteSpace(logName);

        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Log}/{logName}";

        try
        {
            return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraSystemLogModel, CreateHeader(apiKey));
        }
        catch (HttpRequestException)
        {
            return null;
        }
    }

    public async Task<AzuraSystemLogsModel?> GetSystemLogsAsync(Uri baseUrl, string apiKey)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Logs}";

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraSystemLogsModel, CreateHeader(apiKey));
    }

    public async Task<string?> GetUpdatesAsync(Uri baseUrl, string apiKey)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Updates}";

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.String, CreateHeader(apiKey));
    }

    public async Task ModifyStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId, AzuraAdminStationConfigModel config)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentNullException.ThrowIfNull(config);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");

        await PutToApiAsync(baseUrl, endpoint, JsonSerializer.Serialize(config, JsonSourceGen.Default.AzuraAdminStationConfigModel), CreateHeader(apiKey));
    }

    public async Task RequestInternalSongAsync(Uri baseUrl, string apiKey, int stationId, string songPath)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(songPath);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}/{AzuraCastEndpointConstants.Batch}");

        int lastSlash = songPath.LastIndexOf('/', StringComparison.Ordinal);
        if (lastSlash is -1)
            throw new InvalidOperationException($"Invalid song path: {songPath}.");

        AzuraInternalRequestModel songRequest = new(songPath[..lastSlash], AzuraCastEndpointConstants.Queue, [songPath]);

        await PutToApiAsync(baseUrl, endpoint, JsonSerializer.Serialize(songRequest, JsonSourceGen.Default.AzuraInternalRequestModel), CreateHeader(apiKey));
    }

    public async Task RequestSongAsync(Uri baseUrl, int stationId, string requestId)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(requestId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Request}/{requestId}");

        await PostToApiAsync(baseUrl, endpoint);
    }

    public async Task SkipSongAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Backend}/{AzuraCastEndpointConstants.Skip}");

        await PostToApiAsync(baseUrl, endpoint, headers: CreateHeader(apiKey));
    }

    public async Task<bool> StartStationAsync(Uri baseUrl, string apiKey, int stationId, SlashCommandContext context)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentNullException.ThrowIfNull(context);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");
        AzuraAdminStationConfigModel? config = await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraAdminStationConfigModel, CreateHeader(apiKey));
        if (config is null)
            return false;

        config.IsEnabled = true;
        await ModifyStationAdminConfigAsync(baseUrl, apiKey, stationId, config);

        await context.EditResponseAsync("I activated the station, please wait for it to start up.");
        await Task.Delay(TimeSpan.FromSeconds(10));

        endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Status}");
        AzuraStationStatusModel? status = await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraStationStatusModel, CreateHeader(apiKey));
        if (status is null)
            return false;

        if (!status.BackendRunning || !status.FrontendRunning)
            throw new InvalidOperationException("Station failed to start.");

        if (!config.BackendConfig.WritePlaylistsToLiquidsoap)
            return true;

        // Delay to ensure the station is fully started.
        await Task.Delay(TimeSpan.FromSeconds(5));

        AzuraNowPlayingDataModel? nowPlaying = null;
        bool? firstTime = null;
        while (nowPlaying is null)
        {
            try
            {
                nowPlaying = await GetNowPlayingAsync(baseUrl, apiKey, stationId, noLogging: true);
            }
            catch (Exception e) when (e is HttpRequestException or InvalidOperationException or JsonException)
            {
                firstTime ??= true;
                if (firstTime.Value)
                {
                    await context.EditResponseAsync("You have activated the option \"**Always Write Playlists to Liquidsoap**\" which means you have to wait more time until you can finally use your station.\nI inform you when it's finished.");
                    firstTime = false;
                }

                await Task.Delay(TimeSpan.FromSeconds(30));
            }
        }

        await context.EditResponseAsync("All playlists have been written back to liquidsoap.");

        return true;
    }

    public async Task<bool> StopStationAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");

        AzuraAdminStationConfigModel? config = await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraAdminStationConfigModel, CreateHeader(apiKey));
        if (config is null)
            return false;

        config.IsEnabled = false;

        await ModifyStationAdminConfigAsync(baseUrl, apiKey, stationId, config);

        return true;
    }

    public async Task<IReadOnlyList<AzuraPlaylistStateModel>?> SwitchPlaylistsAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, bool removeOld)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(playlistId);

        IEnumerable<AzuraPlaylistModel>? playlists = await GetPlaylistsAsync(baseUrl, apiKey, stationId);
        if (playlists is null)
            return null;

        List<AzuraPlaylistStateModel> states = [with(1)];

        if (removeOld)
        {
            foreach (AzuraPlaylistModel playlist in playlists.Where(p => p.IsEnabled && p.Id != playlistId))
            {
                await TogglePlaylistAsync(baseUrl, apiKey, stationId, playlist.Id);
                states.Add(new(playlist.Name, !playlist.IsEnabled));
            }
        }

        AzuraPlaylistModel current = playlists.FirstOrDefault(p => p.Id == playlistId) ?? throw new InvalidOperationException(string.Create(CultureInfo.InvariantCulture, $"Playlist with id {playlistId} not found."));
        await TogglePlaylistAsync(baseUrl, apiKey, stationId, current.Id);
        states.Add(new(current.Name, !current.IsEnabled));

        return states;
    }

    public async Task TogglePlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(playlistId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlist}/{playlistId}/{AzuraCastEndpointConstants.Toggle}");

        await PutToApiAsync(baseUrl, endpoint, headers: CreateHeader(apiKey));
    }

    public async Task UpdateInstanceAsync(Uri baseUrl, string apiKey)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Updates}";

        try
        {
            await PutToApiAsync(baseUrl, endpoint, headers: CreateHeader(apiKey), ignoreException: true);
        }
        catch (Exception ex) when (ex is HttpRequestException or InvalidOperationException or OperationCanceledException)
        {
            _logger.WebRequestExpectedFailure(HttpMethod.Put, baseUrl, ex.Message);
        }

        bool online = false;
        AzuraStatusModel? status;
        while (!online)
        {
            await Task.Delay(TimeSpan.FromSeconds(10));

            try
            {
                status = await GetInstanceStatusAsync(baseUrl);
                if (status is null)
                    continue;

                online = status.Online;
            }
            catch (HttpRequestException)
            {
                online = false;
            }
        }
    }

    public async Task<T?> UploadFileAsync<T>(Uri baseUrl, string apiKey, int stationId, string file, string fileName, string filePath, JsonTypeInfo<T> jsonType)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(fileName);
        ArgumentException.ThrowIfNullOrWhiteSpace(filePath);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}");
        string? result = await UploadToApiAsync(baseUrl, endpoint, file, fileName, filePath, CreateHeader(apiKey));
        if (result is null)
            return default;

        try
        {
            return JsonSerializer.Deserialize(result, jsonType);
        }
        catch (JsonException ex)
        {
            throw new InvalidOperationException($"Failed to deserialise result: {result}.", ex);
        }
    }
}
