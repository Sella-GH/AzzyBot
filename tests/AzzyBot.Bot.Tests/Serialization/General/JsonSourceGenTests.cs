using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization.Metadata;

using AzzyBot.Bot.Serialization.General;

using Xunit;

namespace AzzyBot.Bot.Tests.Serialization.General;

public sealed class JsonSourceGenTests
{
    private static void AssertRoundTrip<T>(string json, JsonTypeInfo<T> type)
    {
        // Each text holds every property of its type, so a name that the serialiser does not map changes what is written back.
        T? value = JsonSerializer.Deserialize(json, type);
        string written = JsonSerializer.Serialize(value!, type);

        Assert.True(JsonNode.DeepEquals(JsonNode.Parse(json), JsonNode.Parse(written)), written);
    }

    [Fact]
    public void AnAdminStationConfigSurvivesARoundTrip()
    {
        const string Json = """
            {
              "id": 1,
              "name": "Station",
              "is_enabled": true,
              "backend_config": { "write_playlists_to_liquidsoap": true },
              "enable_requests": true,
              "request_threshold": 15
            }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraAdminStationConfig);
    }

    [Fact]
    public void AnErrorSurvivesARoundTrip()
    {
        const string Json = """
            { "code": 404, "type": "NotFoundException", "message": "Not found", "formatted_message": "<b>Not found</b>" }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraError);
    }

    [Fact]
    public void AFileSurvivesARoundTrip()
    {
        const string Json = """
            { "unique_id": "u1", "song_id": "s1", "path": "folder/file.mp3", "artist": "Artist", "title": "Title", "album": "Album", "length": 180, "length_text": "3:00" }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraFile);
    }

    [Fact]
    public void TheDetailsOfAFileSurviveARoundTrip()
    {
        const string Json = """
            { "unique_id": "u1", "song_id": "s1", "path": "folder/file.mp3", "artist": "Artist", "title": "Title", "album": "Album", "length": 180, "length_text": "3:00", "playlists": [ { "id": 3 } ], "genre": "Pop", "isrc": "ISRC1" }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraFileDetails);
    }

    [Fact]
    public void TheHardwareStatsSurviveARoundTrip()
    {
        const string Json = """
            {
              "Ping": 5,
              "cpu": {
                "total": { "usage": "10", "io_wait": "1", "steal": "0" },
                "cores": [ { "usage": "12", "io_wait": "1", "steal": "0" } ],
                "load": [ 0.5, 0.25, 0.125 ]
              },
              "memory": { "total_readable": "8 GB", "free_readable": "4 GB", "used_readable": "4 GB", "cached_readable": "1 GB" },
              "disk": { "total_readable": "100 GB", "free_readable": "60 GB", "used_readable": "40 GB" },
              "network": [ { "interface_name": "eth0", "received": { "speed_readable": "1 KB" }, "transmitted": { "speed_readable": "2 KB" } } ]
            }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraHardwareStats);
    }

    [Fact]
    public void AnHlsMountSurvivesARoundTrip()
    {
        const string Json = """
            { "id": 1, "name": "hls", "bitrate": 128, "format": "aac", "listeners": 4, "links": { "self": "https://example.com/hls" } }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraHlsMount);
    }

    [Fact]
    public void AMediaItemSurvivesARoundTrip()
    {
        const string Json = """
            { "media": { "artist": "Artist", "title": "Title", "album": "Album", "length": 180 } }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraMediaItem);
    }

    [Fact]
    public void TheNowPlayingDataSurvivesARoundTrip()
    {
        const string Json = """
            {
              "station": {
                "id": 1,
                "name": "Station",
                "shortcode": "station",
                "is_public": true,
                "mounts": [ { "id": 1, "name": "/radio.mp3", "bitrate": 192, "format": "mp3", "url": "https://example.com/listen", "listeners": { "total": 2, "unique": 1 }, "is_default": true } ],
                "hls_enabled": false,
                "hls_is_default": false,
                "hls_url": null
              },
              "now_playing": { "played_at": 1767225600, "duration": 180.5, "playlist": "Default", "is_request": false, "song": { "artist": "Artist", "title": "Title", "album": "Album", "length": 180, "unique_id": "u1", "id": "s1", "text": "Artist - Title", "art": "https://example.com/art.jpg", "genre": "Pop", "isrc": "ISRC1", "lyrics": "" }, "elapsed": 60 },
              "listeners": { "total": 2, "unique": 1 },
              "live": { "is_live": true, "streamer_name": "Streamer", "broadcast_start": 1767225600, "art": null },
              "is_online": true
            }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraNowPlayingData);
    }

    [Fact]
    public void APlaylistSurvivesARoundTrip()
    {
        const string Json = """
            {
              "name": "Default",
              "is_enabled": true,
              "include_in_requests": true,
              "id": 1,
              "short_name": "default",
              "links": { "export": { "pls": "https://example.com/export.pls", "m3u": "https://example.com/export.m3u" } }
            }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraPlaylist);
    }

    [Fact]
    public void ASongThatCanBeRequestedSurvivesARoundTrip()
    {
        const string Json = """
            { "request_id": "r1", "song": { "artist": "Artist", "title": "Title", "album": "Album", "length": 180, "unique_id": "u1", "id": "s1", "text": "Artist - Title", "art": "https://example.com/art.jpg", "genre": "Pop", "isrc": "ISRC1", "lyrics": "" } }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraRequest);
    }

    [Fact]
    public void ARequestInTheQueueSurvivesARoundTrip()
    {
        const string Json = """
            {
              "timestamp": "2026-01-01T12:00:00+00:00",
              "id": 1,
              "track": { "unique_id": "u1", "song_id": "s1", "artist": "Artist", "title": "Title" }
            }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraRequestQueueItem);
    }

    [Fact]
    public void AStationSurvivesARoundTrip()
    {
        const string Json = """
            {
              "id": 1,
              "name": "Station",
              "shortcode": "station",
              "is_public": true,
              "mounts": [ { "id": 1, "name": "/radio.mp3", "bitrate": 192, "format": "mp3", "url": "https://example.com/listen", "listeners": { "total": 2, "unique": 1 }, "is_default": true } ],
              "hls_enabled": false,
              "hls_is_default": false,
              "hls_url": null
            }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraStation);
    }

    [Fact]
    public void AnEntryOfTheHistorySurvivesARoundTrip()
    {
        const string Json = """
            { "played_at": 1767225600, "duration": 180.5, "playlist": "Default", "is_request": false, "song": { "artist": "Artist", "title": "Title", "album": "Album", "length": 180, "unique_id": "u1", "id": "s1", "text": "Artist - Title", "art": "https://example.com/art.jpg", "genre": "Pop", "isrc": "ISRC1", "lyrics": "" }, "streamer": "Streamer", "listeners_start": 1, "listeners_end": 2, "delta_total": 1 }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraStationHistoryItem);
    }

    [Fact]
    public void AListenerSurvivesARoundTrip()
    {
        const string Json = """
            { "ip": "192.0.2.1", "user_agent": "Player", "mount_name": "/radio.mp3" }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraStationListener);
    }

    [Fact]
    public void AnEntryOfTheQueueSurvivesARoundTrip()
    {
        const string Json = """
            { "played_at": 1767225600, "duration": 180.5, "playlist": "Default", "is_request": false, "song": { "artist": "Artist", "title": "Title", "album": "Album", "length": 180, "unique_id": "u1", "id": "s1", "text": "Artist - Title", "art": "https://example.com/art.jpg", "genre": "Pop", "isrc": "ISRC1", "lyrics": "" }, "cued_at": 1767225600 }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraStationQueueItemDetailed);
    }

    [Fact]
    public void TheStatusOfAStationSurvivesARoundTrip()
    {
        const string Json = """
            { "backend_running": true, "frontend_running": true }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraStationStatus);
    }

    [Fact]
    public void TheStatusOfAnInstanceSurvivesARoundTrip()
    {
        const string Json = """
            { "online": true }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraStatus);
    }

    [Fact]
    public void ASystemLogSurvivesARoundTrip()
    {
        const string Json = """
            { "contents": "line" }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraSystemLog);
    }

    [Fact]
    public void TheListOfSystemLogsSurvivesARoundTrip()
    {
        const string Json = """
            { "logs": [ { "name": "AzuraCast Application Log", "key": "azuracast_log" } ] }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraSystemLogs);
    }

    [Fact]
    public void AnUpdateSurvivesARoundTrip()
    {
        const string Json = """
            {
              "current_release": "0.20.0",
              "latest_release": "0.21.0",
              "needs_rolling_update": false,
              "needs_release_update": true,
              "rolling_updates_available": 0,
              "can_switch_to_stable": false
            }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraUpdate);
    }

    [Fact]
    public void AnUpdateErrorSurvivesARoundTrip()
    {
        const string Json = """
            { "formatted_message": "Update failed" }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzuraUpdateError);
    }

    [Fact]
    public void AReleaseOfTheBotSurvivesARoundTrip()
    {
        const string Json = """
            { "name": "2.0.0", "created_at": "2026-01-01T12:00:00Z", "body": "Changes" }
            """;

        AssertRoundTrip(Json, JsonSourceGen.Default.AzzyUpdate);
    }

    [Fact]
    public void AMissingRequiredPropertyIsRefused()
        => Assert.Throws<JsonException>(static () => JsonSerializer.Deserialize("""{ "name": "2.0.0", "body": "Changes" }""", JsonSourceGen.Default.AzzyUpdate));

    [Fact]
    public void ANullForAPropertyThatAllowsNoneIsRefused()
        => Assert.Throws<JsonException>(static () => JsonSerializer.Deserialize("""{ "online": null }""", JsonSourceGen.Default.AzuraStatus));
}
