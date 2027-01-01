using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.Net;
using System.Net.Http;
using System.Net.Mime;
using System.Text;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

namespace AzzyBot.Bot.IntegrationTests.AzuraCast;

/// <summary>
/// Answers as the AzuraCast instance of the server, and keeps the files that the bot uploads.
/// </summary>
internal sealed class FakeAzuraCast
{
    public const string Host = "azuracast.example";

    /// <summary>
    /// A second address of the instance, which needs no lookup of a name in the network.
    /// </summary>
    public const string OtherHost = "localhost";
    public const string StationName = "Trial station";

    private readonly ConcurrentDictionary<string, byte[]> _uploads = [with(StringComparer.Ordinal)];

    /// <summary>
    /// Gets the content of each uploaded file by its path on the station.
    /// </summary>
    public IReadOnlyDictionary<string, byte[]> Uploads
        => _uploads;

    public async Task<HttpResponseMessage> AnswerAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        string path = request.RequestUri?.AbsolutePath ?? string.Empty;

        return (request.Method.Method, path.Split('/')) switch
        {
            ("GET", ["", "api", "status"]) => Json(CreateStatus()),
            ("GET", ["", "api", "station", string id]) => Json(CreateStation(id)),
            ("POST", ["", "api", "station", _, "files"]) => Json(Upload(await request.Content!.ReadAsStringAsync(cancellationToken))),
            _ => new(HttpStatusCode.NotFound)
        };
    }

    private static JsonObject CreateStatus()
        => new() { ["online"] = true };

    private static JsonObject CreateStation(string id)
        => new()
        {
            ["id"] = int.Parse(id, CultureInfo.InvariantCulture),
            ["name"] = StationName,
            ["shortcode"] = "trial",
            ["is_public"] = true,
            ["mounts"] = new JsonArray(),
            ["hls_enabled"] = false,
            ["hls_is_default"] = false,
            ["hls_url"] = null
        };

    private JsonObject Upload(string body)
    {
        JsonNode file = JsonNode.Parse(body)!;
        string path = $"{file["path"]}";
        _uploads[path] = Convert.FromBase64String($"{file["file"]}");

        return new()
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
    }

    private static HttpResponseMessage Json(JsonObject content)
        => new(HttpStatusCode.OK) { Content = new StringContent(content.ToJsonString(), Encoding.UTF8, MediaTypeNames.Application.Json) };
}
