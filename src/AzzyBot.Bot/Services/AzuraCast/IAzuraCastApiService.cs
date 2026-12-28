using System;
using System.Collections.Generic;
using System.Text.Json.Serialization.Metadata;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Data.Entities;

using DSharpPlus.Commands.Processors.SlashCommands;

namespace AzzyBot.Bot.Services.AzuraCast;

public interface IAzuraCastApiService
{
    string AzuraCastPermissionsWiki { get; }
    string FilePath { get; }
    Task CheckForApiPermissionsAsync(AzuraCastEntity azuraCast);
    Task CheckForApiPermissionsAsync(AzuraCastStationEntity station);
    Task DeleteStationSongRequestAsync(Uri baseUrl, string apiKey, int stationId, int requestId = 0);
    Task DownloadPlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, string format, string downloadPath);
    Task<string> DownloadSongArtworkAsync(Uri url, string apiKey, string downloadPath);
    Task<IEnumerable<AzuraFile>> GetFilesLocalAsync(int guildId, int azuraCastId, int databaseId, int stationId);
    Task<IEnumerable<AzuraFile>?> GetFilesOnlineBasicAsync(Uri baseUrl, string apiKey, int stationId);
    Task<IEnumerable<AzuraFileDetails>?> GetFilesOnlineDetailedAsync(Uri baseUrl, string apiKey, int stationId);
    Task<AzuraHardwareStats?> GetHardwareStatsAsync(Uri baseUrl, string apiKey);
    Task<AzuraStatus?> GetInstanceStatusAsync(Uri baseUrl);
    Task<AzuraNowPlayingData?> GetNowPlayingAsync(Uri baseUrl, string apiKey, int stationId, bool logFailure = true);
    Task<AzuraPlaylist?> GetPlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId);
    Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsAsync(Uri baseUrl, string apiKey, int stationId);
    Task<IEnumerable<AzuraPlaylist>?> GetPlaylistsWithRequestsAsync(Uri baseUrl, string apiKey, int stationId);
    Task<AzuraRequest?> GetRequestableSongAsync(Uri baseUrl, string apiKey, int stationId, string? songId = null, string? name = null, string? artist = null, string? album = null);
    Task<IEnumerable<AzuraRequest>?> GetRequestableSongsAsync(Uri baseUrl, string apiKey, int stationId);
    Task<IEnumerable<AzuraSongBasicData>?> GetSongsInPlaylistAsync(Uri baseUrl, string apiKey, int stationId, AzuraPlaylist playlist);
    Task<AzuraSongData?> GetSongInfoAsync(Uri baseUrl, string apiKey, int stationId, string? uniqueId = null, string? songId = null, string? name = null, string? artist = null, string? album = null);
    Task<AzuraStation?> GetStationAsync(Uri baseUrl, string apiKey, int stationId);
    Task<IEnumerable<AzuraAdminStationConfig>?> GetStationsAdminConfigAsync(Uri baseUrl, string apiKey);
    Task<AzuraAdminStationConfig?> GetStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId);
    Task<IEnumerable<AzuraStationHistoryItem>?> GetStationHistoryAsync(Uri baseUrl, string apiKey, int stationId, DateTimeOffset startHistory, DateTimeOffset endHistory);
    Task<IEnumerable<AzuraHlsMount>?> GetStationHlsMountPointsAsync(Uri baseUrl, string apiKey, int stationId);
    Task<IEnumerable<AzuraStationListener>?> GetStationListenersAsync(Uri baseUrl, string apiKey, int stationId);
    Task<AzuraSystemLog?> GetStationLogAsync(Uri baseUrl, string apiKey, int stationId, string logName);
    Task<IEnumerable<AzuraSystemLogEntry>?> GetStationLogsAsync(Uri baseUrl, string apiKey, int stationId);
    Task<IEnumerable<AzuraStationQueueItemDetailed>?> GetStationQueueAsync(Uri baseUrl, string apiKey, int stationId);
    Task<IEnumerable<AzuraRequestQueueItem>?> GetStationRequestItemsAsync(Uri baseUrl, string apiKey, int stationId, bool history);
    Task<AzuraSystemLog?> GetSystemLogAsync(Uri baseUrl, string apiKey, string logName);
    Task<AzuraSystemLogs?> GetSystemLogsAsync(Uri baseUrl, string apiKey);
    Task<string?> GetUpdatesAsync(Uri baseUrl, string apiKey);
    Task ModifyStationAdminConfigAsync(Uri baseUrl, string apiKey, int stationId, AzuraAdminStationConfig config);
    Task RequestInternalSongAsync(Uri baseUrl, string apiKey, int stationId, string songPath);
    Task RequestSongAsync(Uri baseUrl, int stationId, string requestId);
    Task SkipSongAsync(Uri baseUrl, string apiKey, int stationId);
    Task<bool> StartStationAsync(Uri baseUrl, string apiKey, int stationId, SlashCommandContext context);
    Task<bool> StopStationAsync(Uri baseUrl, string apiKey, int stationId);

    /// <summary>
    /// Toggles the playlist and returns what changed. It returns <see langword="null"/> when the playlists cannot be read, and nothing when the station has no playlist with this id.
    /// </summary>
    Task<IReadOnlyList<AzuraPlaylistState>?> SwitchPlaylistsAsync(Uri baseUrl, string apiKey, int stationId, int playlistId, bool removeOld);
    Task TogglePlaylistAsync(Uri baseUrl, string apiKey, int stationId, int playlistId);
    Task UpdateInstanceAsync(Uri baseUrl, string apiKey);
    Task<T?> UploadFileAsync<T>(Uri baseUrl, string apiKey, int stationId, string file, string fileName, string filePath, JsonTypeInfo<T> jsonType);
}
