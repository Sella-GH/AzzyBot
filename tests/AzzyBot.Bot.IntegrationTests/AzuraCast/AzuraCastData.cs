using System.Text.Json.Nodes;

namespace AzzyBot.Bot.IntegrationTests.AzuraCast;

/// <summary>
/// The stations, playlists and logs of the instance in the form in which AzuraCast sends them.
/// </summary>
internal static class AzuraCastData
{
    public const string StationName = "Trial station";
    public const string LogName = "trial_log";
    public const int MorningPlaylistId = 11;
    public const int EveningPlaylistId = 12;

    public static JsonObject CreateStatus()
        => new() { ["online"] = true };

    public static JsonObject CreateStation(int id)
        => new()
        {
            ["id"] = id,
            ["name"] = StationName,
            ["shortcode"] = "trial",
            ["is_public"] = true,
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

        return [log];
    }

    public static JsonObject CreateLog(string name)
        => new() { ["contents"] = $"The lines of {name}" };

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

    public static JsonObject CreateFile(string path)
        => new()
        {
            ["unique_id"] = "a1b2c3",
            ["song_id"] = "d4e5f6",
            ["path"] = path,
            ["artist"] = "Trial artist",
            ["title"] = "Trial title",
            ["length"] = 61,
            ["length_text"] = "1:01",
            ["playlists"] = new JsonArray()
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
