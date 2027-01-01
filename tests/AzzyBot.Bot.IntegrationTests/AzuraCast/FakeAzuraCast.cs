using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Mime;
using System.Text;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

namespace AzzyBot.Bot.IntegrationTests.AzuraCast;

/// <summary>
/// Answers as the AzuraCast instance of every server, and keeps what the bot changes in it.
/// </summary>
internal sealed class FakeAzuraCast
{
    public const string Host = "azuracast.example";

    /// <summary>
    /// A second address, which needs no lookup of a name in the network, and whose instance has an update waiting.
    /// </summary>
    public const string OtherHost = "localhost";

    /// <summary>
    /// A key to which the instance gives no access.
    /// </summary>
    public const string RefusedKey = "no-real-refused-key";
    private const string KeyHeader = "X-API-Key";
    private readonly ConcurrentDictionary<string, byte[]> _uploads = [with(StringComparer.Ordinal)];
    private readonly ConcurrentDictionary<int, JsonObject> _stations = [];
    private readonly TaskCompletionSource _update = new(TaskCreationOptions.RunContinuationsAsynchronously);

    /// <summary>
    /// Gets the content of each uploaded file by its path on the station.
    /// </summary>
    public IReadOnlyDictionary<string, byte[]> Uploads
        => _uploads;

    /// <summary>
    /// Gets a task that ends when the bot starts the update of an instance.
    /// </summary>
    public Task Update
        => _update.Task;

    /// <summary>
    /// Returns the settings of a station as the bot left them.
    /// </summary>
    public JsonObject ReadStation(int id)
        => _stations.GetOrAdd(id, AzuraCastData.CreateStationConfig);

    public async Task<HttpResponseMessage> AnswerAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        string path = request.RequestUri?.AbsolutePath ?? string.Empty;
        string[] parts = (path.StartsWith("/api/", StringComparison.Ordinal)) ? path["/api/".Length..].Split('/') : [];

        if (parts is ["status"])
            return Json(AzuraCastData.CreateStatus());

        if (!HasAccess(request))
            return new(HttpStatusCode.Forbidden);

        string body = (request.Content is null)
            ? string.Empty
            : await request.Content.ReadAsStringAsync(cancellationToken);

        return parts.FirstOrDefault() switch
        {
            "admin" => AnswerAdmin(request.Method.Method, parts[1..], body, string.Equals(request.RequestUri?.Host, OtherHost, StringComparison.Ordinal)),
            "station" => AnswerStation(request.Method.Method, parts[1..], body),
            _ => new(HttpStatusCode.NotFound)
        };
    }

    private HttpResponseMessage AnswerAdmin(string method, string[] parts, string body, bool needsUpdate)
        => (method, parts) switch
        {
            ("GET", ["station", string id]) => Json(ReadStation(ToNumber(id)).DeepClone()),
            ("PUT", ["station", string id]) => Change(ToNumber(id), JsonNode.Parse(body)!.AsObject()),
            ("GET", ["logs"]) => Json(AzuraCastData.CreateSystemLogs()),
            ("GET", ["log", string name]) => Json(AzuraCastData.CreateLog(name)),
            ("GET", ["updates"]) => Json(AzuraCastData.CreateUpdates(needsUpdate)),
            ("PUT", ["updates"]) => StartUpdate(),
            _ => new(HttpStatusCode.NotFound)
        };

    private HttpResponseMessage AnswerStation(string method, string[] parts, string body)
        => (method, parts) switch
        {
            ("GET", [string id]) => Json(AzuraCastData.CreateStation(ToNumber(id))),
            ("GET", [_, "status"]) => Json(AzuraCastData.CreateStationStatus()),
            ("GET", [_, "logs"]) => Json(AzuraCastData.CreateLogs()),
            ("GET", [_, "log", string name]) => Json(AzuraCastData.CreateLog(name)),
            ("GET", [_, "playlists"]) => Json(AzuraCastData.CreatePlaylists()),
            ("GET", [_, "playlist", string id, "export", string format]) => Text(AzuraCastData.CreateExport(id, format)),
            ("POST", [_, "files"]) => Json(Upload(body)),
            _ => new(HttpStatusCode.NotFound)
        };

    private static bool HasAccess(HttpRequestMessage request)
        => request.Headers.TryGetValues(KeyHeader, out IEnumerable<string>? keys) && !keys.Contains(RefusedKey, StringComparer.Ordinal);

    private static int ToNumber(string id)
        => int.Parse(id, CultureInfo.InvariantCulture);

    private HttpResponseMessage Change(int id, JsonObject changes)
    {
        JsonObject station = ReadStation(id).DeepClone().AsObject();
        foreach ((string name, JsonNode? value) in changes)
        {
            station[name] = value?.DeepClone();
        }

        _stations[id] = station;

        return new(HttpStatusCode.OK);
    }

    private HttpResponseMessage StartUpdate()
    {
        _update.TrySetResult();

        return new(HttpStatusCode.OK);
    }

    private JsonObject Upload(string body)
    {
        JsonNode file = JsonNode.Parse(body)!;
        string path = $"{file["path"]}";
        _uploads[path] = Convert.FromBase64String($"{file["file"]}");

        return AzuraCastData.CreateFile(path);
    }

    private static HttpResponseMessage Json(JsonNode content)
        => new(HttpStatusCode.OK) { Content = new StringContent(content.ToJsonString(), Encoding.UTF8, MediaTypeNames.Application.Json) };

    private static HttpResponseMessage Text(string content)
        => new(HttpStatusCode.OK) { Content = new StringContent(content, Encoding.UTF8, MediaTypeNames.Text.Plain) };
}
