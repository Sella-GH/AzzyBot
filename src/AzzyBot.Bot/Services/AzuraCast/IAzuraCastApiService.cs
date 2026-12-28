using System;
using System.Collections.Generic;
using System.Text.Json.Serialization.Metadata;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Data.Entities;

using DSharpPlus.Commands.Processors.SlashCommands;

namespace AzzyBot.Bot.Services.AzuraCast;

internal interface IAzuraCastApiService
{
    string AzuraCastPermissionsGuide { get; }
    string FilePath { get; }
    Task CheckForApiPermissionsAsync(AzuraCastEntity azuraCast, CancellationToken cancellationToken = default);
    Task CheckForApiPermissionsAsync(AzuraCastStationEntity station, CancellationToken cancellationToken = default);
    Task DeleteStationSongRequestAsync(Uri baseUrl, string apiKey, int stationId, int requestId = 0, CancellationToken cancellationToken = default);
    Task DownloadPlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, string format, string downloadPath, CancellationToken cancellationToken = default);
    Task<string> DownloadSongArtworkAsync(Uri url, string apiKey, string downloadPath, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraFile>> GetFilesLocalAsync(int guildId, int azuraCastId, int databaseId, int stationId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraFile>?> GetFilesOnlineBasicAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraFileDetails>?> GetFilesOnlineDetailedAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<AzuraHardwareStats?> GetHardwareStatsAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default);
    Task<AzuraStatus?> GetInstanceStatusAsync(Uri baseUrl, CancellationToken cancellationToken = default);
    Task<AzuraNowPlayingData?> GetNowPlayingAsync(Uri baseUrl, string apiKey, int stationId, bool logFailure = true, CancellationToken cancellationToken = default);
    Task<AzuraPlaylist?> GetPlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsWithRequestsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<AzuraRequest?> GetRequestableSongAsync(Uri baseUrl, string apiKey, int stationId, string? songId = null, string? name = null, string? artist = null, string? album = null, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraRequest>?> GetRequestableSongsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraSongBasicData>?> GetSongsInPlaylistAsync(Uri baseUrl, string apiKey, int stationId, AzuraPlaylist playlist, CancellationToken cancellationToken = default);
    Task<AzuraSongData?> GetSongInfoAsync(Uri baseUrl, string apiKey, int stationId, string? uniqueId = null, string? songId = null, string? name = null, string? artist = null, string? album = null, CancellationToken cancellationToken = default);
    Task<AzuraStation?> GetStationAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraAdminStationConfig>?> GetStationsAdminConfigAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default);
    Task<AzuraAdminStationConfig?> GetStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraStationHistoryItem>?> GetStationHistoryAsync(Uri baseUrl, string apiKey, int stationId, DateTimeOffset startHistory, DateTimeOffset endHistory, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraHlsMount>?> GetStationHlsMountPointsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraStationListener>?> GetStationListenersAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<AzuraSystemLog?> GetStationLogAsync(Uri baseUrl, string apiKey, int stationId, string logName, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraSystemLogEntry>?> GetStationLogsAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraStationQueueItemDetailed>?> GetStationQueueAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<IEnumerable<AzuraRequestQueueItem>?> GetStationRequestItemsAsync(Uri baseUrl, string apiKey, int stationId, bool history, CancellationToken cancellationToken = default);
    Task<AzuraSystemLog?> GetSystemLogAsync(Uri baseUrl, string apiKey, string logName, CancellationToken cancellationToken = default);
    Task<AzuraSystemLogs?> GetSystemLogsAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default);
    Task<string?> GetUpdatesAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default);
    Task ModifyStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId, AzuraAdminStationConfig config, CancellationToken cancellationToken = default);
    Task RequestInternalSongAsync(Uri baseUrl, string apiKey, int stationId, string songPath, CancellationToken cancellationToken = default);
    Task RequestSongAsync(Uri baseUrl, int stationId, string requestId, CancellationToken cancellationToken = default);
    Task SkipSongAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);
    Task<bool> StartStationAsync(Uri baseUrl, string apiKey, int stationId, SlashCommandContext context, CancellationToken cancellationToken = default);
    Task<bool> StopStationAsync(Uri baseUrl, string apiKey, int stationId, CancellationToken cancellationToken = default);

    /// <summary>
    /// Toggles the playlist and returns what changed. It returns <see langword="null"/> when the playlists cannot be read, and nothing when the station has no playlist with this id.
    /// </summary>
    Task<IReadOnlyList<AzuraPlaylistState>?> SwitchPlaylistsAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, bool removeOld, CancellationToken cancellationToken = default);
    Task TogglePlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, CancellationToken cancellationToken = default);
    Task UpdateInstanceAsync(Uri baseUrl, string apiKey, CancellationToken cancellationToken = default);
    Task<T?> UploadFileAsync<T>(Uri baseUrl, string apiKey, int stationId, string file, string fileName, string filePath, JsonTypeInfo<T> jsonType, CancellationToken cancellationToken = default);
}
