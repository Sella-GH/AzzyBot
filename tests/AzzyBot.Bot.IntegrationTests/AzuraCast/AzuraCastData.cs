using System;
using System.Globalization;
using System.Linq;
using System.Text.Json.Nodes;

using AzzyBot.Core.Constants;

namespace AzzyBot.Bot.IntegrationTests.AzuraCast;

/// <summary>
/// The stations, playlists and logs of the instance in the form in which AzuraCast sends them.
/// </summary>
internal static class AzuraCastData
{
    public const string StationName = "Trial station";
    public const string LogName = "trial_log";

    /// <summary>
    /// A log that is larger than a file may be on Discord.
    /// </summary>
    public const string LargeLogName = "large_log";
    public const int MorningPlaylistId = 11;
    public const int EveningPlaylistId = 12;

    /// <summary>
    /// A song that members can request, and one that already waits in the queue.
    /// </summary>
    public const string SongId = "d4e5f6";
    public const string QueuedSongId = "q7r8s9";
    public const string LongSongId = "l1m2n3";
    public const string UntitledSongId = "u4v5w6";
    public const int PendingRequestId = 5;
    public const string SongPath = "Music/trial.mp3";

    /// <summary>
    /// The only day on which the stations played a song.
    /// </summary>
    public const string HistoryDay = "2026-04-03";

    /// <summary>
    /// Gets the first bytes of a picture, which is enough for a file that nobody draws.
    /// </summary>
    public static byte[] Picture
        => [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

    public static JsonObject CreateStatus()
        => new() { ["online"] = true };

    public static JsonObject CreateStation(JsonObject config)
        => new()
        {
            ["id"] = (int)config["id"]!,
            ["name"] = StationName,
            ["shortcode"] = "trial",
            ["is_public"] = (bool)config["is_public"]!,
            ["mounts"] = new JsonArray(),
            ["hls_enabled"] = false,
            ["hls_is_default"] = false,
            ["hls_url"] = null
        };

    public static JsonObject CreateStationConfig(int id)
        => new()
        {
            ["id"] = id,
            ["name"] = StationName,
            ["is_enabled"] = true,
            ["is_public"] = true,
            ["enable_requests"] = true,
            ["request_threshold"] = 0,
            ["backend_config"] = new JsonObject() { ["write_playlists_to_liquidsoap"] = false }
        };

    public static JsonObject CreateStationStatus()
        => new() { ["backend_running"] = true, ["frontend_running"] = true };

    public static JsonObject CreateSystemLogs()
        => new() { ["logs"] = CreateLogs() };

    public static JsonArray CreateLogs()
    {
        JsonObject log = new() { ["name"] = "Trial log", ["key"] = LogName };
        JsonObject largeLog = new() { ["name"] = "Large log", ["key"] = LargeLogName };

        return [log, largeLog];
    }

    public static JsonObject CreateLog(string name)
        => new()
        {
            ["contents"] = (string.Equals(name, LargeLogName, StringComparison.Ordinal))
                ? new string('x', FileSizeConstants.DiscordFileSize + 1)
                : $"The lines of {name}"
        };

    public static JsonObject CreateUpdates(bool needsUpdate)
        => new()
        {
            ["current_release"] = "1.0.0",
            ["latest_release"] = (needsUpdate) ? "1.0.1" : "1.0.0",
            ["needs_rolling_update"] = false,
            ["needs_release_update"] = needsUpdate,
            ["rolling_updates_available"] = 0,
            ["can_switch_to_stable"] = false
        };

    public static JsonArray CreatePlaylists()
        => [CreatePlaylist(MorningPlaylistId, "Morning show", "morning_show", isEnabled: true), CreatePlaylist(EveningPlaylistId, "Evening show", "evening_show", isEnabled: false)];

    public static string CreateExport(string id, string format)
        => $"Playlist {id} as {format}";

    public static JsonArray CreateFiles()
    {
        JsonObject playlist = new() { ["id"] = MorningPlaylistId };
        JsonObject file = CreateFile(SongPath);
        file["playlists"] = new JsonArray(playlist);

        return [file];
    }

    public static JsonArray CreateMediaItems()
    {
        JsonObject item = new() { ["media"] = CreateFile(SongPath) };

        return [item];
    }

    public static JsonArray CreateRequestableSongs(int station)
    {
        JsonObject longSong = CreateRequestableSong(station, LongSongId);
        longSong["song"]!["title"] = string.Concat(Enumerable.Repeat("\U0001F3B5", 60));
        JsonObject untitledSong = CreateRequestableSong(station, UntitledSongId);
        untitledSong["song"]!["title"] = string.Empty;
        untitledSong["song"]!["artist"] = string.Empty;

        return [CreateRequestableSong(station, SongId), CreateRequestableSong(station, QueuedSongId), longSong, untitledSong];
    }

    public static JsonArray CreatePendingRequests()
    {
        JsonObject request = new()
        {
            ["id"] = PendingRequestId,
            ["timestamp"] = "2026-04-03T10:00:00+00:00",
            ["track"] = new JsonObject() { ["unique_id"] = "unique-pending", ["song_id"] = "pending", ["artist"] = "Trial artist", ["title"] = "Trial title" }
        };

        return [request];
    }

    public static JsonArray CreateQueue(int station)
    {
        JsonObject item = CreatePlayedSong(station, QueuedSongId);
        item["cued_at"] = 0;

        return [item];
    }

    public static JsonArray CreateHistory(int station, string query)
    {
        if (!query.Contains($"start={HistoryDay}", StringComparison.Ordinal))
            return [];

        JsonObject item = CreatePlayedSong(station, SongId);
        item["streamer"] = string.Empty;
        item["listeners_start"] = 1;
        item["listeners_end"] = 2;
        item["delta_total"] = 1;

        return [item];
    }

    public static JsonObject CreateNowPlaying(JsonObject config)
    {
        JsonObject song = CreatePlayedSong((int)config["id"]!, SongId);
        song["elapsed"] = 10;

        return new()
        {
            ["station"] = CreateStation(config),
            ["now_playing"] = song,
            ["listeners"] = new JsonObject() { ["total"] = 1, ["unique"] = 1 },
            ["live"] = new JsonObject() { ["is_live"] = false, ["streamer_name"] = string.Empty },
            ["is_online"] = true
        };
    }

    public static JsonObject CreateFile(string path)
        => new()
        {
            ["unique_id"] = "a1b2c3",
            ["song_id"] = SongId,
            ["path"] = path,
            ["artist"] = "Trial artist",
            ["title"] = "Trial title",
            ["length"] = 61,
            ["length_text"] = "1:01",
            ["playlists"] = new JsonArray()
        };

    private static JsonObject CreateRequestableSong(int station, string songId)
        => new() { ["request_id"] = $"request-{songId}", ["song"] = CreateSong(station, songId) };

    private static JsonObject CreatePlayedSong(int station, string songId)
        => new()
        {
            ["played_at"] = 1_775_210_400,
            ["duration"] = 61,
            ["playlist"] = "Morning show",
            ["is_request"] = false,
            ["song"] = CreateSong(station, songId)
        };

    private static JsonObject CreateSong(int station, string songId)
        => new()
        {
            ["id"] = songId,
            ["unique_id"] = $"unique-{songId}",
            ["text"] = "Trial artist - Trial title",
            ["art"] = string.Create(CultureInfo.InvariantCulture, $"https://{FakeAzuraCast.Host}/api/station/{station}/art/unique-{songId}"),
            ["artist"] = "Trial artist",
            ["title"] = "Trial title",
            ["album"] = "Trial album"
        };

    private static JsonObject CreatePlaylist(int id, string name, string shortName, bool isEnabled)
        => new()
        {
            ["id"] = id,
            ["name"] = name,
            ["short_name"] = shortName,
            ["is_enabled"] = isEnabled,
            ["include_in_requests"] = true
        };
}
