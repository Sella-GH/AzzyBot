using System;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.Json.Serialization.Metadata;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Models.General;
using AzzyBot.Bot.Serialization.General;

using Xunit;

namespace AzzyBot.Bot.Tests.Serialization.General;

public sealed class JsonSourceGenTests
{
    private const string Song = """
        { "artist": "Artist", "title": "Title", "album": "Album", "length": 180, "unique_id": "u1", "id": "s1", "text": "Artist - Title", "art": "https://example.com/art.jpg", "genre": "Pop", "isrc": "ISRC1", "lyrics": "" }
        """;

    [Theory]
    [InlineData(typeof(AzuraAdminStationConfig), """
        {
          "id": 1,
          "name": "Station",
          "is_enabled": true,
          "backend_config": { "write_playlists_to_liquidsoap": true },
          "enable_requests": true,
          "request_threshold": 15
        }
        """)]
    [InlineData(typeof(AzuraError), """
        { "code": 404, "type": "NotFoundException", "message": "Not found", "formatted_message": "<b>Not found</b>" }
        """)]
    [InlineData(typeof(AzuraFileDetails), """
        { "unique_id": "u1", "song_id": "s1", "path": "folder/file.mp3", "artist": "Artist", "title": "Title", "album": "Album", "length": 180, "length_text": "3:00", "playlists": [ { "id": 3 } ], "genre": "Pop", "isrc": "ISRC1" }
        """)]
    [InlineData(typeof(AzuraHardwareStats), """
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
        """)]
    [InlineData(typeof(AzuraHlsMount), """
        { "id": 1, "name": "hls", "bitrate": 128, "format": "aac", "listeners": 4, "links": { "self": "https://example.com/hls" } }
        """)]
    [InlineData(typeof(AzuraMediaItem), """
        { "media": { "artist": "Artist", "title": "Title", "album": "Album", "length": 180 } }
        """)]
    [InlineData(typeof(AzuraNowPlayingData), $$"""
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
          "now_playing": { "played_at": 1767225600, "duration": 180.5, "playlist": "Default", "is_request": false, "song": {{Song}}, "elapsed": 60 },
          "listeners": { "total": 2, "unique": 1 },
          "live": { "is_live": true, "streamer_name": "Streamer", "broadcast_start": 1767225600, "art": null },
          "is_online": true
        }
        """)]
    [InlineData(typeof(AzuraPlaylist), """
        {
          "name": "Default",
          "is_enabled": true,
          "include_in_requests": true,
          "id": 1,
          "short_name": "default"
        }
        """)]
    [InlineData(typeof(AzuraRequest), $$"""
        { "request_id": "r1", "song": {{Song}} }
        """)]
    [InlineData(typeof(AzuraRequestQueueItem), """
        {
          "timestamp": "2026-01-01T12:00:00+00:00",
          "id": 1,
          "track": { "unique_id": "u1", "song_id": "s1", "artist": "Artist", "title": "Title" }
        }
        """)]
    [InlineData(typeof(AzuraStationHistoryItem), $$"""
        { "played_at": 1767225600, "duration": 180.5, "playlist": "Default", "is_request": false, "song": {{Song}}, "streamer": "Streamer", "listeners_start": 1, "listeners_end": 2, "delta_total": 1 }
        """)]
    [InlineData(typeof(AzuraStationListener), """
        { "ip": "192.0.2.1", "user_agent": "Player", "mount_name": "/radio.mp3" }
        """)]
    [InlineData(typeof(AzuraStationQueueItemDetailed), $$"""
        { "played_at": 1767225600, "duration": 180.5, "playlist": "Default", "is_request": false, "song": {{Song}}, "cued_at": 1767225600 }
        """)]
    [InlineData(typeof(AzuraStationStatus), """
        { "backend_running": true, "frontend_running": true }
        """)]
    [InlineData(typeof(AzuraStatus), """
        { "online": true }
        """)]
    [InlineData(typeof(AzuraSystemLog), """
        { "contents": "line" }
        """)]
    [InlineData(typeof(AzuraSystemLogs), """
        { "logs": [ { "name": "AzuraCast Application Log", "key": "azuracast_log" } ] }
        """)]
    [InlineData(typeof(AzuraUpdate), """
        {
          "current_release": "0.20.0",
          "latest_release": "0.21.0",
          "needs_rolling_update": false,
          "needs_release_update": true,
          "rolling_updates_available": 0,
          "can_switch_to_stable": false
        }
        """)]
    [InlineData(typeof(AzuraUpdateError), """
        { "formatted_message": "Update failed" }
        """)]
    [InlineData(typeof(AzzyUpdate), """
        { "name": "2.0.0", "created_at": "2026-01-01T12:00:00Z", "body": "Changes" }
        """)]
    public void EveryPropertySurvivesARoundTrip(Type type, string json)
    {
        // Each text holds every property of its type, so a name that the serialiser does not map changes what is written back.
        JsonTypeInfo typeInfo = JsonSourceGen.Default.GetTypeInfo(type)!;

        object? value = JsonSerializer.Deserialize(json, typeInfo);
        string written = JsonSerializer.Serialize(value, typeInfo);

        Assert.True(JsonNode.DeepEquals(JsonNode.Parse(json), JsonNode.Parse(written)), written);
    }

    [Fact]
    public void ANullForAPropertyThatAllowsNoneIsRefused()
        => Assert.Throws<JsonException>(static () => JsonSerializer.Deserialize("""{ "contents": null }""", JsonSourceGen.Default.AzuraSystemLog));

    [Fact]
    public void AStatusWithoutAValueIsRefused()
        => Assert.Throws<JsonException>(static () => JsonSerializer.Deserialize("""{ "online": null }""", JsonSourceGen.Default.AzuraStatus));
}
