using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization.Metadata;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Models.General;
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

internal sealed class AzuraCastApiService(ILogger<AzuraCastApiService> logger, IDiscordBotService botService, IWebRequestService webService, TimeProvider timeProvider) : IAzuraCastApiService
{
    private readonly ILogger<AzuraCastApiService> _logger = logger;
    private readonly IDiscordBotService _botService = botService;
    private readonly IWebRequestService _webService = webService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public string AzuraCastPermissionsGuide { get; } = "Please review your [permissions](https://azzybot.github.sellara.dev/guides/azuracast-api-keys.html) set.";
    public string FilePath { get; } = Path.Join(AppDomain.CurrentDomain.BaseDirectory, "Modules", "AzuraCast", "Files");

    private static Dictionary<string, string> CreateHeader(string apiKey)
        => new(1, StringComparer.Ordinal)
        {
            ["X-API-Key"] = apiKey
        };

    private static bool MatchesOptionalFilter(string? filter, string? value)
        => filter is null || string.Equals(value, filter, StringComparison.OrdinalIgnoreCase);

    public Task CheckForApiPermissionsAsync(AzuraCastEntity azuraCast, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);

        return CheckForApiPermissionsCoreAsync(azuraCast, cancellationToken);
    }

    public Task CheckForApiPermissionsAsync(AzuraCastStationEntity station, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(station);

        return CheckForApiPermissionsCoreAsync(station, cancellationToken);
    }

    private async Task CheckForApiPermissionsCoreAsync(AzuraCastEntity azuraCast, CancellationToken cancellationToken)
    {
        IEnumerable<Task> tasks = azuraCast.Stations
            .Select(async station => await CheckForStationApiPermissionsAsync(station, cancellationToken))
            .Prepend(CheckForAdminApiPermissionsAsync(azuraCast, cancellationToken));

        await Task.WhenAll(tasks);
    }

    private async Task CheckForApiPermissionsCoreAsync(AzuraCastStationEntity station, CancellationToken cancellationToken)
        => await CheckForStationApiPermissionsAsync(station, cancellationToken);

    private async Task CheckForAdminApiPermissionsAsync(AzuraCastEntity azuraCast, CancellationToken cancellationToken)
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

        IReadOnlyList<string> missing = await ExecuteApiPermissionCheckAsync(apis, adminApiKey, cancellationToken);
        if (missing.Count is 0)
            return;

        StringBuilder builder = new();
        builder.AppendLine("I can't access the following administrative endpoints:");
        foreach (string api in missing)
        {
            builder.AppendLine(api);
        }

        builder.AppendLine(AzuraCastPermissionsGuide);

        await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, builder.ToString());
    }

    private async Task CheckForStationApiPermissionsAsync(AzuraCastStationEntity station, CancellationToken cancellationToken)
    {
        Uri baseUrl = new(Crypto.Decrypt(station.AzuraCast.BaseUrl));
        // No slash before "api", because the text of the Uri already ends with one.
        string apiUrl = $"{baseUrl}api";
        int stationId = station.StationId;
        string adminApiKey = Crypto.Decrypt(station.AzuraCast.AdminApiKey);
        AzuraAdminStationConfig? config;
        try
        {
            config = await GetStationAdminConfigAsync(baseUrl, adminApiKey, stationId, cancellationToken);
        }
        catch (AzuraCastRequestException)
        {
            // This check reports only missing permissions, and the log already holds the failed request.
            return;
        }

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
        IReadOnlyList<string> missing = await ExecuteApiPermissionCheckAsync(apis, apiKey, cancellationToken);
        if (missing.Count is 0)
            return;

        StringBuilder builder = new();
        builder.AppendLine(CultureConstants.UserText, $"I can't access the following endpoints for station **{config.Name}**:");
        foreach (string api in missing)
        {
            builder.AppendLine(api);
        }

        builder.AppendLine(AzuraCastPermissionsGuide);

        await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, builder.ToString());
    }

    private Task<IReadOnlyList<string>> ExecuteApiPermissionCheckAsync(List<Uri> apis, string apiKey, CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(apis);
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(apis.Count, nameof(apis));

        return ExecuteApiPermissionCheckCoreAsync(apis, apiKey, cancellationToken);
    }

    private async Task<IReadOnlyList<string>> ExecuteApiPermissionCheckCoreAsync(List<Uri> apis, string apiKey, CancellationToken cancellationToken)
    {
        IReadOnlyList<Uri> refused = await _webService.CheckForApiPermissionsAsync(apis, CreateHeader(apiKey), cancellationToken);

        return [.. refused.Select(static api => api.AbsolutePath)];
    }

    private Task DeleteToApiAsync(Uri baseUrl, string endpoint, Dictionary<string, string>? headers = null, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        return DeleteToApiCoreAsync(baseUrl, endpoint, headers, cancellationToken);
    }

    private async Task DeleteToApiCoreAsync(Uri baseUrl, string endpoint, Dictionary<string, string>? headers, CancellationToken cancellationToken)
    {
        Uri uri = new($"{baseUrl}api/{endpoint}");
        try
        {
            await _webService.DeleteAsync(uri, headers, cancellationToken: cancellationToken);
        }
        catch (HttpRequestException exception)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Delete} to API, url: {uri}.", exception);
        }
    }

    /// <summary>
    /// Reads an endpoint and returns <see langword="null"/> when it refuses the API key.
    /// A request that is not required also returns <see langword="null"/> after the errors that throw an <see cref="AzuraCastRequestException"/> otherwise.
    /// </summary>
    private Task<string?> GetFromApiAsync(Uri baseUrl, string endpoint, Dictionary<string, string>? headers = null, bool isRequired = true, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        return GetFromApiCoreAsync(baseUrl, endpoint, headers, isRequired, cancellationToken);
    }

    private Task<T?> GetFromApiAsync<T>(Uri baseUrl, string endpoint, JsonTypeInfo<T> jsonType, Dictionary<string, string>? headers = null, bool logFailure = true, bool isRequired = true, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        return GetFromApiCoreAsync<T>(baseUrl, endpoint, jsonType, headers, logFailure, isRequired, cancellationToken);
    }

    private async Task<string?> GetFromApiCoreAsync(Uri baseUrl, string endpoint, Dictionary<string, string>? headers, bool isRequired, CancellationToken cancellationToken)
    {
        Uri url = new($"{baseUrl}api/{endpoint}");
        try
        {
            WebRequestOptions options = new() { AcceptJson = true, ThrowsOnClientError = isRequired };
            return await _webService.GetWebAsync(url, headers, options, cancellationToken);
        }
        catch (HttpRequestException exception) when (exception.StatusCode is HttpStatusCode status and >= HttpStatusCode.BadRequest and < HttpStatusCode.InternalServerError)
        {
            throw AzuraCastRequestException.ForStatus(endpoint, status, exception);
        }
        catch (HttpRequestException exception)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Get} from API, url: {url}.", exception);
        }
    }

    private async Task<T?> GetFromApiCoreAsync<T>(Uri baseUrl, string endpoint, JsonTypeInfo<T> jsonType, Dictionary<string, string>? headers, bool logFailure, bool isRequired, CancellationToken cancellationToken)
    {
        Uri uri = new($"{baseUrl}api/{endpoint}");
        WebRequestOptions options = new() { AcceptJson = true, LogFailure = logFailure, ThrowsOnClientError = isRequired };
        string? body;
        try
        {
            body = await _webService.GetWebAsync(uri, headers, options, cancellationToken);
        }
        catch (HttpRequestException exception) when (exception.StatusCode is HttpStatusCode status and >= HttpStatusCode.BadRequest and < HttpStatusCode.InternalServerError)
        {
            throw AzuraCastRequestException.ForStatus(endpoint, status, exception);
        }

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
                    await _botService.LogExceptionAsync(new InvalidOperationException($"API returned an error: {error.Message}"), _timeProvider.GetLocalNow());
                    return default;
                }
            }
            catch (JsonException)
            {
                // The body is no error model either, so report the original deserialisation failure.
                throw new InvalidOperationException($"Failed to deserialise the answer of the endpoint {endpoint} as {jsonType.Type.Name}.", jsonException);
            }

            throw new InvalidOperationException($"Failed to deserialise the answer of the endpoint {endpoint} as {jsonType.Type.Name}.", jsonException);
        }
    }

    private Task<IEnumerable<T>?> GetFromApiListAsync<T>(Uri baseUrl, string endpoint, JsonTypeInfo<IEnumerable<T>> jsonType, Dictionary<string, string>? headers = null, bool isRequired = true, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        return GetFromApiListCoreAsync<T>(baseUrl, endpoint, jsonType, headers, isRequired, cancellationToken);
    }

    private async Task<IEnumerable<T>?> GetFromApiListCoreAsync<T>(Uri baseUrl, string endpoint, JsonTypeInfo<IEnumerable<T>> jsonType, Dictionary<string, string>? headers, bool isRequired, CancellationToken cancellationToken)
    {
        string? body = await GetFromApiAsync(baseUrl, endpoint, headers, isRequired, cancellationToken);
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
                    await _botService.LogExceptionAsync(new InvalidOperationException($"API returned an error: {error.Message}"), _timeProvider.GetLocalNow());
                    return default;
                }
            }
            catch (JsonException)
            {
                // The body is no error model either, so report the original deserialisation failure.
                throw new InvalidOperationException($"Failed to deserialise the answer of the endpoint {endpoint} as a list of {typeof(T).Name}.", jsonException);
            }

            throw new InvalidOperationException($"Failed to deserialise the answer of the endpoint {endpoint} as a list of {typeof(T).Name}.", jsonException);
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

    private Task PostToApiAsync(Uri baseUrl, string endpoint, string? content = null, Dictionary<string, string>? headers = null, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        return PostToApiCoreAsync(baseUrl, endpoint, content, headers, cancellationToken);
    }

    private async Task PostToApiCoreAsync(Uri baseUrl, string endpoint, string? content, Dictionary<string, string>? headers, CancellationToken cancellationToken)
    {
        Uri uri = new($"{baseUrl}api/{endpoint}");
        try
        {
            await _webService.PostWebAsync(uri, content, headers, cancellationToken: cancellationToken);
        }
        catch (HttpRequestException exception)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Post} to API, url: {uri}.", exception);
        }
    }

    private Task PutToApiAsync(Uri baseUrl, string endpoint, string? content = null, Dictionary<string, string>? headers = null, bool ignoreException = false, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);

        return PutToApiCoreAsync(baseUrl, endpoint, content, headers, ignoreException, cancellationToken);
    }

    private async Task PutToApiCoreAsync(Uri baseUrl, string endpoint, string? content, Dictionary<string, string>? headers, bool ignoreException, CancellationToken cancellationToken)
    {
        Uri uri = new($"{baseUrl}api/{endpoint}");
        try
        {
            await _webService.PutWebAsync(uri, content, headers, cancellationToken: cancellationToken);
        }
        catch (HttpRequestException exception)
        {
            if (ignoreException)
                return;

            throw new InvalidOperationException($"Failed {HttpMethod.Put} to API, url: {uri}.", exception);
        }
    }

    private Task<string?> UploadToApiAsync(Uri baseUrl, string endpoint, string file, string fileName, string filePath, Dictionary<string, string>? headers = null, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(endpoint);
        ArgumentException.ThrowIfNullOrWhiteSpace(fileName);
        ArgumentException.ThrowIfNullOrWhiteSpace(filePath);

        return UploadToApiCoreAsync(baseUrl, endpoint, file, fileName, filePath, headers, cancellationToken);
    }

    private async Task<string?> UploadToApiCoreAsync(Uri baseUrl, string endpoint, string file, string fileName, string filePath, Dictionary<string, string>? headers, CancellationToken cancellationToken)
    {
        Uri uri = new($"{baseUrl}api/{endpoint}");
        try
        {
            WebRequestOptions options = new() { AcceptJson = true };
            return await _webService.UploadAsync(uri, file, fileName, filePath, headers, options, cancellationToken);
        }
        catch (HttpRequestException exception) when (exception.StatusCode is HttpStatusCode status and >= HttpStatusCode.BadRequest and < HttpStatusCode.InternalServerError)
        {
            throw AzuraCastRequestException.ForStatus(endpoint, status, exception);
        }
        catch (HttpRequestException exception)
        {
            throw new InvalidOperationException($"Failed {HttpMethod.Post} to API, url: {uri}.", exception);
        }
    }

    public Task DeleteStationSongRequestAsync(Uri baseUrl, string apiKey, int stationId, int requestId = 0, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return DeleteStationSongRequestCoreAsync(baseUrl, apiKey, stationId, requestId, cancellationToken);
    }

    private async Task DeleteStationSongRequestCoreAsync(Uri baseUrl, string apiKey, int stationId, int requestId, CancellationToken cancellationToken)
    {
        string target = (requestId is 0)
            ? AzuraCastEndpointConstants.Clear
            : requestId.ToString(CultureInfo.InvariantCulture);

        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Reports}/{AzuraCastEndpointConstants.Requests}/{target}");

        if (requestId is 0)
        {
            await PostToApiAsync(baseUrl, endpoint, headers: CreateHeader(apiKey), cancellationToken: cancellationToken);
        }
        else
        {
            await DeleteToApiAsync(baseUrl, endpoint, CreateHeader(apiKey), cancellationToken);
        }
    }

    public Task DownloadPlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, string format, string downloadPath, CancellationToken cancellationToken = default)
    {
        ArgumentNullException.ThrowIfNull(baseUrl);
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentException.ThrowIfNullOrWhiteSpace(format);
        ArgumentException.ThrowIfNullOrWhiteSpace(downloadPath);

        return DownloadPlaylistCoreAsync(baseUrl, apiKey, stationId, playlistId, format, downloadPath, cancellationToken);
    }

    private async Task DownloadPlaylistCoreAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, string format, string downloadPath, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlist}/{playlistId}/{AzuraCastEndpointConstants.Export}/{format}");
        Uri uri = new($"{baseUrl}api/{endpoint}");
        WebRequestOptions options = new() { AcceptJson = true };
        await _webService.DownloadAsync(uri, downloadPath, CreateHeader(apiKey), options, cancellationToken);
    }

    public Task<string> DownloadSongArtworkAsync(Uri url, string apiKey, string downloadPath, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentException.ThrowIfNullOrWhiteSpace(downloadPath);

        return DownloadSongArtworkCoreAsync(url, apiKey, downloadPath, cancellationToken);
    }

    private async Task<string> DownloadSongArtworkCoreAsync(Uri url, string apiKey, string downloadPath, CancellationToken cancellationToken)
    {
        WebRequestOptions options = new() { AcceptImage = true };
        return await _webService.DownloadAsync(url, downloadPath, CreateHeader(apiKey), options, cancellationToken);
    }

    public Task<IEnumerable<AzuraFile>> GetFilesLocalAsync(int guildId, int azuraCastId, int databaseId, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(azuraCastId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(databaseId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetFilesLocalCoreAsync(guildId, azuraCastId, databaseId, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraFile>> GetFilesLocalCoreAsync(int guildId, int azuraCastId, int databaseId, int stationId, CancellationToken cancellationToken)
    {
        string file = GetLocalFile(guildId, azuraCastId, databaseId, stationId);
        if (string.IsNullOrEmpty(file))
        {
            _logger.LocalFileNotFound(stationId, databaseId, azuraCastId, guildId);
            return [];
        }

        string content = await FileSharedUtils.GetFileContentAsync(file, cancellationToken);
        if (string.IsNullOrEmpty(content))
        {
            _logger.LocalFileContentNotFound(stationId, databaseId, azuraCastId, guildId);
            return [];
        }

        try
        {
            return JsonSerializer.Deserialize(content, JsonSourceGen.Default.IEnumerableAzuraFile)
                ?? throw new InvalidOperationException($"The file {Path.GetFileName(file)} holds no list of {nameof(AzuraFile)}.");
        }
        catch (JsonException exception)
        {
            throw new InvalidOperationException($"Failed to deserialise the file {Path.GetFileName(file)} as a list of {nameof(AzuraFile)}.", exception);
        }
    }

    public Task<IEnumerable<AzuraFile>?> GetFilesOnlineBasicAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetFilesOnlineBasicCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraFile>?> GetFilesOnlineBasicCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraFile, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<IEnumerable<AzuraFileDetails>?> GetFilesOnlineDetailedAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetFilesOnlineDetailedCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraFileDetails>?> GetFilesOnlineDetailedCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraFileDetails, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<AzuraHardwareStats?> GetHardwareStatsAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        return GetHardwareStatsCoreAsync(baseUrl, apiKey, cancellationToken);
    }

    private async Task<AzuraHardwareStats?> GetHardwareStatsCoreAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken)
    {
        const string Endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Server}/{AzuraCastEndpointConstants.Stats}";
        AzuraHardwareStats? stats = await GetFromApiAsync(baseUrl, Endpoint, JsonSourceGen.Default.AzuraHardwareStats, CreateHeader(apiKey), cancellationToken: cancellationToken);
        if (stats is null)
            return null;

        stats.Ping = await _webService.GetPingAsync(baseUrl, cancellationToken);

        return stats;
    }

    public async Task<AzuraStatus?> GetInstanceStatusAsync(Uri baseUrl, CancellationToken cancellationToken = default)
    {
        const string Endpoint = AzuraCastEndpointConstants.Status;

        return await GetFromApiAsync(baseUrl, Endpoint, JsonSourceGen.Default.AzuraStatus, logFailure: false, isRequired: false, cancellationToken: cancellationToken);
    }

    public Task<AzuraNowPlayingData?> GetNowPlayingAsync(Uri baseUrl, string apiKey, int stationId, bool logFailure = true, CancellationToken cancellationToken = default)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetNowPlayingCoreAsync(baseUrl, apiKey, stationId, logFailure, cancellationToken);
    }

    private async Task<AzuraNowPlayingData?> GetNowPlayingCoreAsync(Uri baseUrl, string apiKey, int stationId, bool logFailure, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.NowPlaying}/{stationId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraNowPlayingData, CreateHeader(apiKey), logFailure, isRequired: false, cancellationToken);
    }

    public Task<AzuraPlaylist?> GetPlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetPlaylistCoreAsync(baseUrl, apiKey, stationId, playlistId, cancellationToken);
    }

    private async Task<AzuraPlaylist?> GetPlaylistCoreAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlist}/{playlistId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraPlaylist, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetPlaylistsCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlists}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraPlaylist, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsWithRequestsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetPlaylistsWithRequestsCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsWithRequestsCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        IEnumerable<AzuraPlaylist>? playlists = await GetPlaylistsAsync(baseUrl, apiKey, stationId, cancellationToken);

        return playlists?.Where(static p => p.IncludeInRequests);
    }

    public Task<AzuraRequest?> GetRequestableSongAsync(Uri baseUrl, string apiKey, int stationId, string? songId = null, string? name = null, string? artist = null, string? album = null, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetRequestableSongCoreAsync(baseUrl, apiKey, stationId, songId, name, artist, album, cancellationToken);
    }

    private async Task<AzuraRequest?> GetRequestableSongCoreAsync(Uri baseUrl, string apiKey, int stationId, string? songId, string? name, string? artist, string? album, CancellationToken cancellationToken)
    {
        IEnumerable<AzuraRequest>? songs = await GetRequestableSongsAsync(baseUrl, apiKey, stationId, cancellationToken);

        return songs?.FirstOrDefault(request =>
            MatchesOptionalFilter(songId, request.Song.SongId)
                && MatchesOptionalFilter(name, request.Song.Title)
                && MatchesOptionalFilter(artist, request.Song.Artist)
                && MatchesOptionalFilter(album, request.Song.Album));
    }

    public Task<IEnumerable<AzuraRequest>?> GetRequestableSongsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetRequestableSongsCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraRequest>?> GetRequestableSongsCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Requests}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraRequest, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<IEnumerable<AzuraSongBasicData>?> GetSongsInPlaylistAsync(Uri baseUrl, string apiKey, int stationId, AzuraPlaylist playlist, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentNullException.ThrowIfNull(playlist);

        return GetSongsInPlaylistCoreAsync(baseUrl, apiKey, stationId, playlist, cancellationToken);
    }

    private async Task<IEnumerable<AzuraSongBasicData>?> GetSongsInPlaylistCoreAsync(Uri baseUrl, string apiKey, int stationId, AzuraPlaylist playlist, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}/{AzuraCastFilterConstants.List}?{AzuraCastFilterConstants.SearchPhrase}={AzuraCastFilterConstants.Playlist}:{Uri.EscapeDataString(playlist.ShortName)}");

        IEnumerable<AzuraMediaItem>? songs = await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraMediaItem, CreateHeader(apiKey), cancellationToken: cancellationToken);

        return songs?.Select(static mediaItem => new AzuraSongBasicData()
        {
            Title = mediaItem.Media.Title,
            Artist = mediaItem.Media.Artist,
            Album = mediaItem.Media.Album,
            Length = mediaItem.Media.Length
        });
    }

    public Task<AzuraSongData?> GetSongInfoAsync(Uri baseUrl, string apiKey, int stationId, string? uniqueId = null, string? songId = null, string? name = null, string? artist = null, string? album = null, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetSongInfoCoreAsync(baseUrl, apiKey, stationId, uniqueId, songId, name, artist, album, cancellationToken);
    }

    private async Task<AzuraSongData?> GetSongInfoCoreAsync(Uri baseUrl, string apiKey, int stationId, string? uniqueId, string? songId, string? name, string? artist, string? album, CancellationToken cancellationToken)
    {
        IEnumerable<AzuraFile>? songs = await GetFilesOnlineBasicAsync(baseUrl, apiKey, stationId, cancellationToken);
        if (songs is null)
            return null;

        AzuraFile? song = songs.FirstOrDefault(file =>
            MatchesOptionalFilter(uniqueId, file.UniqueId)
                && MatchesOptionalFilter(songId, file.SongId)
                && MatchesOptionalFilter(name, file.Title)
                && MatchesOptionalFilter(artist, file.Artist)
                && MatchesOptionalFilter(album, file.Album))
            ?? throw new InvalidOperationException($"Song {name} not found.");

        return new()
        {
            UniqueId = song.UniqueId,
            SongId = song.SongId,
            Length = song.Length,
            Album = song.Album ?? string.Empty,
            Artist = song.Artist,
            Title = song.Title,
            Text = $"{song.Title} - {song.Artist}",
            Art = string.Create(CultureInfo.InvariantCulture, $"{baseUrl}api/{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Art}/{song.UniqueId}"
)
        };
    }

    public Task<AzuraStation?> GetStationAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetStationCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<AzuraStation?> GetStationCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraStation, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<IEnumerable<AzuraAdminStationConfig>?> GetStationsAdminConfigAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        return GetStationsAdminConfigCoreAsync(baseUrl, apiKey, cancellationToken);
    }

    private async Task<IEnumerable<AzuraAdminStationConfig>?> GetStationsAdminConfigCoreAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken)
    {
        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Stations}";

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraAdminStationConfig, CreateHeader(apiKey), isRequired: false, cancellationToken);
    }

    public Task<AzuraAdminStationConfig?> GetStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetStationAdminConfigCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<AzuraAdminStationConfig?> GetStationAdminConfigCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraAdminStationConfig, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<IEnumerable<AzuraStationHistoryItem>?> GetStationHistoryAsync(Uri baseUrl, string apiKey, int stationId, DateTimeOffset startHistory, DateTimeOffset endHistory, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetStationHistoryCoreAsync(baseUrl, apiKey, stationId, startHistory, endHistory, cancellationToken);
    }

    private async Task<IEnumerable<AzuraStationHistoryItem>?> GetStationHistoryCoreAsync(Uri baseUrl, string apiKey, int stationId, DateTimeOffset startHistory, DateTimeOffset endHistory, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.History}?{AzuraCastFilterConstants.Start}={startHistory:yyyy-MM-dd}&{AzuraCastFilterConstants.End}={endHistory:yyyy-MM-dd}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraStationHistoryItem, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<IEnumerable<AzuraStationListener>?> GetStationListenersAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetStationListenersCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraStationListener>?> GetStationListenersCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Listeners}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraStationListener, CreateHeader(apiKey), isRequired: false, cancellationToken);
    }

    public Task<AzuraSystemLog?> GetStationLogAsync(Uri baseUrl, string apiKey, int stationId, string logName, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(logName);

        return GetStationLogCoreAsync(baseUrl, apiKey, stationId, logName, cancellationToken);
    }

    private async Task<AzuraSystemLog?> GetStationLogCoreAsync(Uri baseUrl, string apiKey, int stationId, string logName, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Log}/{Uri.EscapeDataString(logName)}");

        try
        {
            return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraSystemLog, CreateHeader(apiKey), isRequired: false, cancellationToken: cancellationToken);
        }
        catch (HttpRequestException)
        {
            return null;
        }
    }

    public Task<IEnumerable<AzuraSystemLogEntry>?> GetStationLogsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetStationLogsCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraSystemLogEntry>?> GetStationLogsCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Logs}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraSystemLogEntry, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<IEnumerable<AzuraHlsMount>?> GetStationHlsMountPointsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetStationHlsMountPointsCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraHlsMount>?> GetStationHlsMountPointsCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.HlsStreams}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraHlsMount, CreateHeader(apiKey), isRequired: false, cancellationToken);
    }

    public Task<IEnumerable<AzuraStationQueueItemDetailed>?> GetStationQueueAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetStationQueueCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<IEnumerable<AzuraStationQueueItemDetailed>?> GetStationQueueCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Queue}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraStationQueueItemDetailed, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<IEnumerable<AzuraRequestQueueItem>?> GetStationRequestItemsAsync(Uri baseUrl, string apiKey, int stationId, bool history, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return GetStationRequestItemsCoreAsync(baseUrl, apiKey, stationId, history, cancellationToken);
    }

    private async Task<IEnumerable<AzuraRequestQueueItem>?> GetStationRequestItemsCoreAsync(Uri baseUrl, string apiKey, int stationId, bool history, CancellationToken cancellationToken)
    {
        string endpoint = (history)
            ? string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Reports}/{AzuraCastEndpointConstants.Requests}?{AzuraCastFilterConstants.Type}={AzuraCastFilterConstants.History}"
)
            : string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Reports}/{AzuraCastEndpointConstants.Requests}?{AzuraCastFilterConstants.Type}={AzuraCastFilterConstants.Pending}");

        return await GetFromApiListAsync(baseUrl, endpoint, JsonSourceGen.Default.IEnumerableAzuraRequestQueueItem, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<AzuraSystemLog?> GetSystemLogAsync(Uri baseUrl, string apiKey, string logName, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentException.ThrowIfNullOrWhiteSpace(logName);

        return GetSystemLogCoreAsync(baseUrl, apiKey, logName, cancellationToken);
    }

    private async Task<AzuraSystemLog?> GetSystemLogCoreAsync(Uri baseUrl, string apiKey, string logName, CancellationToken cancellationToken)
    {
        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Log}/{Uri.EscapeDataString(logName)}";

        try
        {
            return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraSystemLog, CreateHeader(apiKey), isRequired: false, cancellationToken: cancellationToken);
        }
        catch (HttpRequestException)
        {
            return null;
        }
    }

    public Task<AzuraSystemLogs?> GetSystemLogsAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        return GetSystemLogsCoreAsync(baseUrl, apiKey, cancellationToken);
    }

    private async Task<AzuraSystemLogs?> GetSystemLogsCoreAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken)
    {
        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Logs}";

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraSystemLogs, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<string?> GetUpdatesAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        return GetUpdatesCoreAsync(baseUrl, apiKey, cancellationToken);
    }

    private async Task<string?> GetUpdatesCoreAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken)
    {
        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Updates}";

        return await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.String, CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task ModifyStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId, AzuraAdminStationConfig config, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentNullException.ThrowIfNull(config);

        return ModifyStationAdminConfigCoreAsync(baseUrl, apiKey, stationId, config, cancellationToken);
    }

    private async Task ModifyStationAdminConfigCoreAsync(Uri baseUrl, string apiKey, int stationId, AzuraAdminStationConfig config, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");

        await PutToApiAsync(baseUrl, endpoint, JsonSerializer.Serialize(config, JsonSourceGen.Default.AzuraAdminStationConfig), CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task RequestInternalSongAsync(Uri baseUrl, string apiKey, int stationId, string songPath, CancellationToken cancellationToken = default)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(songPath);

        return RequestInternalSongCoreAsync(baseUrl, apiKey, stationId, songPath, cancellationToken);
    }

    private async Task RequestInternalSongCoreAsync(Uri baseUrl, string apiKey, int stationId, string songPath, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}/{AzuraCastEndpointConstants.Batch}");

        int lastSlash = songPath.LastIndexOf('/', StringComparison.Ordinal);
        if (lastSlash is -1)
            throw new InvalidOperationException($"Invalid song path: {songPath}.");

        AzuraInternalRequest songRequest = new(songPath[..lastSlash], AzuraCastEndpointConstants.Queue, [songPath]);

        await PutToApiAsync(baseUrl, endpoint, JsonSerializer.Serialize(songRequest, JsonSourceGen.Default.AzuraInternalRequest), CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task RequestSongAsync(Uri baseUrl, int stationId, string requestId, CancellationToken cancellationToken = default)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(requestId);

        return RequestSongCoreAsync(baseUrl, stationId, requestId, cancellationToken);
    }

    private async Task RequestSongCoreAsync(Uri baseUrl, int stationId, string requestId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Request}/{requestId}");

        await PostToApiAsync(baseUrl, endpoint, cancellationToken: cancellationToken);
    }

    public Task SkipSongAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return SkipSongCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task SkipSongCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Backend}/{AzuraCastEndpointConstants.Skip}");

        await PostToApiAsync(baseUrl, endpoint, headers: CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task<bool> StartStationAsync(Uri baseUrl, string apiKey, int stationId, SlashCommandContext context, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentNullException.ThrowIfNull(context);

        return StartStationCoreAsync(baseUrl, apiKey, stationId, context, cancellationToken);
    }

    private async Task<bool> StartStationCoreAsync(Uri baseUrl, string apiKey, int stationId, SlashCommandContext context, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");
        AzuraAdminStationConfig? config = await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraAdminStationConfig, CreateHeader(apiKey), cancellationToken: cancellationToken);
        if (config is null)
            return false;

        config.IsEnabled = true;
        await ModifyStationAdminConfigAsync(baseUrl, apiKey, stationId, config, cancellationToken);

        await context.EditResponseAsync("I activated the station, please wait for it to start up.");
        await Task.Delay(TimeSpan.FromSeconds(10), _timeProvider, cancellationToken);

        endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Status}");
        AzuraStationStatus? status = await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraStationStatus, CreateHeader(apiKey), cancellationToken: cancellationToken);
        if (status is null)
            return false;

        if (!status.BackendRunning || !status.FrontendRunning)
            throw new InvalidOperationException("Station failed to start.");

        if (!config.BackendConfig.WritePlaylistsToLiquidsoap)
            return true;

        // Delay to ensure the station is fully started.
        await Task.Delay(TimeSpan.FromSeconds(5), _timeProvider, cancellationToken);

        AzuraNowPlayingData? nowPlaying = null;
        bool? firstTime = null;
        while (nowPlaying is null)
        {
            try
            {
                nowPlaying = await GetNowPlayingAsync(baseUrl, apiKey, stationId, logFailure: false, cancellationToken: cancellationToken);
            }
            catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException or JsonException)
            {
                firstTime ??= true;
                if (firstTime.Value)
                {
                    await context.EditResponseAsync("You have activated the option \"**Always Write Playlists to Liquidsoap**\" which means you have to wait more time until you can finally use your station.\nI inform you when it's finished.");
                    firstTime = false;
                }

                await Task.Delay(TimeSpan.FromSeconds(30), _timeProvider, cancellationToken);
            }
        }

        await context.EditResponseAsync("All playlists have been written back to liquidsoap.");

        return true;
    }

    public Task<bool> StopStationAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return StopStationCoreAsync(baseUrl, apiKey, stationId, cancellationToken);
    }

    private async Task<bool> StopStationCoreAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Station}/{stationId}");

        AzuraAdminStationConfig? config = await GetFromApiAsync(baseUrl, endpoint, JsonSourceGen.Default.AzuraAdminStationConfig, CreateHeader(apiKey), cancellationToken: cancellationToken);
        if (config is null)
            return false;

        config.IsEnabled = false;

        await ModifyStationAdminConfigAsync(baseUrl, apiKey, stationId, config, cancellationToken);

        return true;
    }

    public Task<IReadOnlyList<AzuraPlaylistState>?> SwitchPlaylistsAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, bool removeOld, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);

        return SwitchPlaylistsCoreAsync(baseUrl, apiKey, stationId, playlistId, removeOld, cancellationToken);
    }

    private async Task<IReadOnlyList<AzuraPlaylistState>?> SwitchPlaylistsCoreAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, bool removeOld, CancellationToken cancellationToken)
    {
        IEnumerable<AzuraPlaylist>? playlists = await GetPlaylistsAsync(baseUrl, apiKey, stationId, cancellationToken);
        if (playlists is null)
            return null;

        // Before every change, so that a wrong id leaves all playlists as they are.
        AzuraPlaylist? current = playlists.FirstOrDefault(p => p.Id == playlistId);
        if (current is null)
            return [];

        List<AzuraPlaylistState> states = [with(1)];

        if (removeOld)
        {
            foreach (AzuraPlaylist playlist in playlists.Where(p => p.IsEnabled && p.Id != playlistId))
            {
                await TogglePlaylistAsync(baseUrl, apiKey, stationId, playlist.Id, cancellationToken);
                states.Add(new(playlist.Name, !playlist.IsEnabled));
            }
        }

        await TogglePlaylistAsync(baseUrl, apiKey, stationId, current.Id, cancellationToken);
        states.Add(new(current.Name, !current.IsEnabled));

        return states;
    }

    public Task TogglePlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(playlistId);

        return TogglePlaylistCoreAsync(baseUrl, apiKey, stationId, playlistId, cancellationToken);
    }

    private async Task TogglePlaylistCoreAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Playlist}/{playlistId}/{AzuraCastEndpointConstants.Toggle}");

        await PutToApiAsync(baseUrl, endpoint, headers: CreateHeader(apiKey), cancellationToken: cancellationToken);
    }

    public Task UpdateInstanceAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);

        return UpdateInstanceCoreAsync(baseUrl, apiKey, cancellationToken);
    }

    private async Task UpdateInstanceCoreAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken)
    {
        string endpoint = $"{AzuraCastEndpointConstants.Admin}/{AzuraCastEndpointConstants.Updates}";

        try
        {
            await PutToApiAsync(baseUrl, endpoint, headers: CreateHeader(apiKey), ignoreException: true, cancellationToken: cancellationToken);
        }
        catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException || (exception is OperationCanceledException && !cancellationToken.IsCancellationRequested))
        {
            _logger.WebRequestExpectedFailure(HttpMethod.Put, baseUrl, exception.Message);
        }

        bool online = false;
        AzuraStatus? status;
        while (!online)
        {
            await Task.Delay(TimeSpan.FromSeconds(10), _timeProvider, cancellationToken);

            try
            {
                status = await GetInstanceStatusAsync(baseUrl, cancellationToken);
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

    public Task<T?> UploadFileAsync<T>(Uri baseUrl, string apiKey, int stationId, string file, string fileName, string filePath, JsonTypeInfo<T> jsonType, CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(apiKey);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(stationId);
        ArgumentException.ThrowIfNullOrWhiteSpace(fileName);
        ArgumentException.ThrowIfNullOrWhiteSpace(filePath);
        ArgumentNullException.ThrowIfNull(jsonType);

        return UploadFileCoreAsync<T>(baseUrl, apiKey, stationId, file, fileName, filePath, jsonType, cancellationToken);
    }

    private async Task<T?> UploadFileCoreAsync<T>(Uri baseUrl, string apiKey, int stationId, string file, string fileName, string filePath, JsonTypeInfo<T> jsonType, CancellationToken cancellationToken)
    {
        string endpoint = string.Create(CultureInfo.InvariantCulture, $"{AzuraCastEndpointConstants.Station}/{stationId}/{AzuraCastEndpointConstants.Files}");
        string? result = await UploadToApiAsync(baseUrl, endpoint, file, fileName, filePath, CreateHeader(apiKey), cancellationToken);
        if (result is null)
            return default;

        try
        {
            return JsonSerializer.Deserialize(result, jsonType);
        }
        catch (JsonException exception)
        {
            throw new InvalidOperationException($"Failed to deserialise the answer of the endpoint {endpoint} as {jsonType.Type.Name}.", exception);
        }
    }
}
