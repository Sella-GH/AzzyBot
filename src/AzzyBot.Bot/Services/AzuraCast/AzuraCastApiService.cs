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
        AzuraAdminStationConfig? config = await GetStationAdminConfigAsync(baseUrl, adminApiKey, stationId);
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
        catch (HttpRequestException exception)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Delete} to API, url: {uri}.", exception);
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
        catch (HttpRequestException exception)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Get} from API, url: {url}.", exception);
        }
    }

    private async Task<T?> GetFromApiAsync<T>(Uri baseUrl, string endpoint, JsonTypeInfo<T> jsonType, Dictionary<string, string>? headers = null, bool logFailure = true)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        Uri uri = new($"{baseUrl}api/{endpoint}");
        string? body = await _webService.GetWebAsync(uri, headers, acceptJson: true, logFailure: logFailure);
        if (body is null)
            return default;

        if (typeof(T) == typeof(string) && body is T stringBody)
            return stringBody;

        try
        {
            return JsonSerializer.Deserialize(body, jsonType);
        }
        catch (JsonException jsonException)
        {
            AzuraError? error;
            try
            {
                error = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraError);
                if (error is not null && error.Code is not 0)
                {
                    await _botService.LogExceptionAsync(new InvalidOperationException($"API returned an error: {error.Message}"), DateTimeOffset.Now);
                    return default;
                }
            }
            catch (JsonException)
            {
                // The body is no error model either, so report the original deserialisation failure.
                throw new InvalidOperationException($"Failed to deserialise body: {body}.", jsonException);
            }

            throw new InvalidOperationException($"Failed to deserialise body: {body}.", jsonException);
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
        catch (JsonException jsonException)
        {
            AzuraError? error;
            try
            {
                error = JsonSerializer.Deserialize(body, JsonSourceGen.Default.AzuraError);
                if (error is not null)
                {
                    await _botService.LogExceptionAsync(new InvalidOperationException($"API returned an error: {error.Message}"), DateTimeOffset.Now);
                    return default;
                }
            }
            catch (JsonException)
            {
                // The body is no error model either, so report the original deserialisation failure.
                throw new InvalidOperationException($"Failed to deserialise body: {body}.", jsonException);
            }

            throw new InvalidOperationException($"Failed to deserialise body: {body}.", jsonException);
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
        catch (HttpRequestException exception)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Post} to API, url: {uri}.", exception);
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
        catch (HttpRequestException exception)
        {
            if (ignoreException)
                return;

            throw new InvalidOperationException($"Failed {HttpMethod.Put} to API, url: {uri}.", exception);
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
        catch (HttpRequestException exception)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Post} to API, url: {uri}.", exception);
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

    public async Task<IEnumerable<AzuraFile>> GetFilesLocalAsync(int guildId, int azuraCastId, int databaseId, int stationId)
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
            return JsonSerializer.Deserialize(content, JsonSourceGen.Default.IEnumerableAzuraFile)
                ?? throw new InvalidOperationException($"Could not deserialise content: {content}.");
        }
        catch (JsonException exception)
        {
            throw new InvalidOperationException($"Failed to deserialise content: {content}.", exception);
        }
    }

    public async Task<IEnumerable<AzuraFile>?> GetFilesOnlineBasicAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraFile, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraFileDetails>?> GetFilesOnlineDetailedAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraFileDetails, CreateHeader(apiKey));
    }

    public async Task<AzuraHardwareStats?> GetHardwareStatsAsync(Uri baseUrl, string apiKey)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        const string Endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Server}/{AzuraCastEndpointConstants.Stats}";
        AzuraHardwareStats? stats = await GetFromApiAsync(baseUrl, Endpoint, JsonSourceGen.Default.AzuraHardwareStats, CreateHeader(apiKey));
        if (stats is null)
            return null;

        stats.Ping = await _webService.GetPingAsync(baseUrl);

        return stats;
    }

    public async Task<AzuraStatus?> GetInstanceStatusAsync(Uri baseUrl)
    {
        const string Endpoint = AzuraCastEndpointConstants.Status;

        return await GetFromApiAsync(baseUrl, Endpoint, JsonSourceGen.Default.AzuraStatus, logFailure: false);
    }

    public async Task<AzuraNowPlayingData?> GetNowPlayingAsync(Uri baseUrl, string apiKey, int stationId, bool logFailure = true)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.NowPlaying}/{stationId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraNowPlayingData, CreateHeader(apiKey), logFailure);
    }

    public async Task<AzuraPlaylist?> GetPlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlist}/{playlistId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraPlaylist, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlists}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraPlaylist, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsWithRequestsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        IEnumerable<AzuraPlaylist>? playlists = await GetPlaylistsAsync(baseUrl, apiKey, stationId);

        return playlists?.Where(static p => p.IncludeInRequests);
    }

    public async Task<AzuraRequest?> GetRequestableSongAsync(Uri baseUrl, string apiKey, int stationId, string? songId = null, string? name = null, string? artist = null, string? album = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        IEnumerable<AzuraRequest>? songs = await GetRequestableSongsAsync(baseUrl, apiKey, stationId);

        return songs?.FirstOrDefault(request =>
            MatchesOptionalFilter(songId, request.Song.SongId) &&
            MatchesOptionalFilter(name, request.Song.Title) &&
            MatchesOptionalFilter(artist, request.Song.Artist) &&
            MatchesOptionalFilter(album, request.Song.Album));
    }

    public async Task<IEnumerable<AzuraRequest>?> GetRequestableSongsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Requests}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraRequest, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraSongBasicData>?> GetSongsInPlaylistAsync(Uri baseUrl, string apiKey, int stationId, AzuraPlaylist playlist)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentNullException.ThrowIfNull(playlist);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}/{AzuraCastFilterConstants.List}?{AzuraCastFilterConstants.SearchPhrase}={AzuraCastFilterConstants.Playlist}:{playlist.ShortName}");

        IEnumerable<AzuraMediaItem>? songs = await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraMediaItem, CreateHeader(apiKey));

        return songs?.Select(static mediaItem => new AzuraSongBasicData()
        {
            Title = mediaItem.Media.Title,
            Artist = mediaItem.Media.Artist,
            Album = mediaItem.Media.Album,
            Length = mediaItem.Media.Length
        });
    }

    public async Task<AzuraSongData?> GetSongInfoAsync(Uri baseUrl, string apiKey, AzuraCastStationEntity station, bool online, string? uniqueId = null, string? songId = null, string? name = null, string? artist = null, string? album = null)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentNullException.ThrowIfNull(station);

        IEnumerable<AzuraFile>? songs = (online)
            ? await GetFilesOnlineBasicAsync(baseUrl, apiKey, station.StationId)
            : await GetFilesLocalAsync(station.AzuraCast.GuildId, station.AzuraCastId, station.Id, station.StationId);

        if (songs is null)
            return null;

        AzuraFile? song = songs.FirstOrDefault(file =>
            MatchesOptionalFilter(uniqueId, file.UniqueId) &&
            MatchesOptionalFilter(songId, file.SongId) &&
            MatchesOptionalFilter(name, file.Title) &&
            MatchesOptionalFilter(artist, file.Artist) &&
            MatchesOptionalFilter(album, file.Album)) ??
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

    public async Task<AzuraStation?> GetStationAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraStation, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraAdminStationConfig>?> GetStationsAdminConfigAsync(Uri baseUrl, string apiKey)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Stations}";

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraAdminStationConfig, CreateHeader(apiKey));
    }

    public async Task<AzuraAdminStationConfig?> GetStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraAdminStationConfig, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraStationHistoryItem>?> GetStationHistoryAsync(Uri baseUrl, string apiKey, int stationId, DateTimeOffset startHistory, DateTimeOffset endHistory)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.History}?{AzuraCastFilterConstants.Start}={startHistory:yyyy-MM-dd}&{AzuraCastFilterConstants.End}={endHistory:yyyy-MM-dd}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraStationHistoryItem, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraStationListener>?> GetStationListenersAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Listeners}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraStationListener, CreateHeader(apiKey));
    }

    public async Task<AzuraSystemLog?> GetStationLogAsync(Uri baseUrl, string apiKey, int stationId, string logName)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(logName);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Log}/{logName}");

        try
        {
            return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraSystemLog, CreateHeader(apiKey));
        }
        catch (HttpRequestException)
        {
            return null;
        }
    }

    public async Task<IEnumerable<AzuraSystemLogEntry>?> GetStationLogsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Logs}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraSystemLogEntry, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraHlsMount>?> GetStationHlsMountPointsAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.HlsStreams}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraHlsMount, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraStationQueueItemDetailed>?> GetStationQueueAsync(Uri baseUrl, string apiKey, int stationId)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Queue}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraStationQueueItemDetailed, CreateHeader(apiKey));
    }

    public async Task<IEnumerable<AzuraRequestQueueItem>?> GetStationRequestItemsAsync(Uri baseUrl, string apiKey, int stationId, bool history)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        string endpoint = (history)
            ? string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Reports}/{AzuraCastEndpointConstants.Requests}?{AzuraCastFilterConstants.Type}={AzuraCastFilterConstants.History}"
)
            : string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Reports}/{AzuraCastEndpointConstants.Requests}?{AzuraCastFilterConstants.Type}={AzuraCastFilterConstants.Pending}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraRequestQueueItem, CreateHeader(apiKey));
    }

    public async Task<AzuraSystemLog?> GetSystemLogAsync(Uri baseUrl, string apiKey, string logName)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentException.ThrowIfNullOrWhiteSpace(logName);

        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Log}/{logName}";

        try
        {
            return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraSystemLog, CreateHeader(apiKey));
        }
        catch (HttpRequestException)
        {
            return null;
        }
    }

    public async Task<AzuraSystemLogs?> GetSystemLogsAsync(Uri baseUrl, string apiKey)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Logs}";

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraSystemLogs, CreateHeader(apiKey));
    }

    public async Task<string?> GetUpdatesAsync(Uri baseUrl, string apiKey)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Updates}";

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.String, CreateHeader(apiKey));
    }

    public async Task ModifyStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId, AzuraAdminStationConfig config)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentNullException.ThrowIfNull(config);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");

        await PutToApiAsync(baseUrl, endpoint, JsonSerializer.Serialize(config, JsonSourceGen.Default.AzuraAdminStationConfig), CreateHeader(apiKey));
    }

    public async Task RequestInternalSongAsync(Uri baseUrl, string apiKey, int stationId, string songPath)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(songPath);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}/{AzuraCastEndpointConstants.Batch}");

        int lastSlash = songPath.LastIndexOf('/', StringComparison.Ordinal);
        if (lastSlash is -1)
            throw new InvalidOperationException($"Invalid song path: {songPath}.");

        AzuraInternalRequest songRequest = new(songPath[..lastSlash], AzuraCastEndpointConstants.Queue, [songPath]);

        await PutToApiAsync(baseUrl, endpoint, JsonSerializer.Serialize(songRequest, JsonSourceGen.Default.AzuraInternalRequest), CreateHeader(apiKey));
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
        AzuraAdminStationConfig? config = await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraAdminStationConfig, CreateHeader(apiKey));
        if (config is null)
            return false;

        config.IsEnabled = true;
        await ModifyStationAdminConfigAsync(baseUrl, apiKey, stationId, config);

        await context.EditResponseAsync("I activated the station, please wait for it to start up.");
        await Task.Delay(TimeSpan.FromSeconds(10));

        endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Status}");
        AzuraStationStatus? status = await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraStationStatus, CreateHeader(apiKey));
        if (status is null)
            return false;

        if (!status.BackendRunning || !status.FrontendRunning)
            throw new InvalidOperationException("Station failed to start.");

        if (!config.BackendConfig.WritePlaylistsToLiquidsoap)
            return true;

        // Delay to ensure the station is fully started.
        await Task.Delay(TimeSpan.FromSeconds(5));

        AzuraNowPlayingData? nowPlaying = null;
        bool? firstTime = null;
        while (nowPlaying is null)
        {
            try
            {
                nowPlaying = await GetNowPlayingAsync(baseUrl, apiKey, stationId, logFailure: false);
            }
            catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException or JsonException)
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

        AzuraAdminStationConfig? config = await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraAdminStationConfig, CreateHeader(apiKey));
        if (config is null)
            return false;

        config.IsEnabled = false;

        await ModifyStationAdminConfigAsync(baseUrl, apiKey, stationId, config);

        return true;
    }

    public async Task<IReadOnlyList<AzuraPlaylistState>?> SwitchPlaylistsAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, bool removeOld)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(playlistId);

        IEnumerable<AzuraPlaylist>? playlists = await GetPlaylistsAsync(baseUrl, apiKey, stationId);
        if (playlists is null)
            return null;

        List<AzuraPlaylistState> states = [with(1)];

        if (removeOld)
        {
            foreach (AzuraPlaylist playlist in playlists.Where(p => p.IsEnabled && p.Id != playlistId))
            {
                await TogglePlaylistAsync(baseUrl, apiKey, stationId, playlist.Id);
                states.Add(new(playlist.Name, !playlist.IsEnabled));
            }
        }

        AzuraPlaylist current = playlists.FirstOrDefault(p => p.Id == playlistId) ?? throw new InvalidOperationException(string.Create(CultureInfo.InvariantCulture, $"Playlist with id {playlistId} not found."));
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
        catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException or OperationCanceledException)
        {
            _logger.WebRequestExpectedFailure(HttpMethod.Put, baseUrl, exception.Message);
        }

        bool online = false;
        AzuraStatus? status;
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
        catch (JsonException exception)
        {
            throw new InvalidOperationException($"Failed to deserialise result: {result}.", exception);
        }
    }
}
