using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Mime;
using System.Text;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

namespace AzzyBot.Bot.IntegrationTests.Discord;

/// <summary>
/// Answers the requests of the bot to the API of Discord, as far as its start and a slash command need them.
/// </summary>
internal sealed class FakeDiscordApi
{
    public const string Host = "discord.com";
    private const string PathPrefix = "/api/v10/";

    private readonly ConcurrentDictionary<string, JsonObject> _commands = [with(StringComparer.Ordinal)];
    private readonly ConcurrentDictionary<string, FakeInteraction> _interactions = [with(StringComparer.Ordinal)];
    private readonly ConcurrentQueue<string> _unknownRequests = [];
    private readonly ConcurrentQueue<JsonObject> _sentMessages = [];
    private readonly ConcurrentQueue<string> _deletedMessages = [];
    private ulong _lastId = 9000;

    /// <summary>
    /// Gets the requests for which there is no answer yet, to which the bot got a 404.
    /// </summary>
    public IReadOnlyCollection<string> UnknownRequests
        => _unknownRequests;

    /// <summary>
    /// Gets the messages that the bot sent on its own, where the channel to a member has the number of the member.
    /// </summary>
    public IReadOnlyCollection<JsonObject> SentMessages
        => _sentMessages;

    /// <summary>
    /// Gets the numbers of the messages in channels that the bot deleted.
    /// </summary>
    public IReadOnlyCollection<string> DeletedMessages
        => _deletedMessages;

    public string CreateId()
        => FakeServer.ToText(Interlocked.Increment(ref _lastId));

    /// <summary>
    /// Returns the command as the bot registered it, or <see langword="null"/>.
    /// </summary>
    public JsonObject? FindCommand(string name)
        => _commands.GetValueOrDefault(name);

    public FakeInteraction AddInteraction(string token)
    {
        FakeInteraction interaction = new();
        _interactions[token] = interaction;

        return interaction;
    }

    [SuppressMessage("Reliability", "CA2000:Dispose objects before losing scope", Justification = "The client that sent the request owns the response (2027-01-01).")]
    public async Task<HttpResponseMessage> AnswerAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        string path = request.RequestUri?.AbsolutePath ?? string.Empty;
        string[] parts = (path.StartsWith(PathPrefix, StringComparison.Ordinal))
            ? path[PathPrefix.Length..].Split('/')
            : [];

        JsonNode? body = await ReadBodyAsync(request.Content, cancellationToken);
        IReadOnlyDictionary<string, byte[]> files = await ReadFilesAsync(request.Content, cancellationToken);

        return (request.Method.Method, parts) switch
        {
            ("GET", ["users", "@me"]) => Json(FakeServer.CreateUser(FakeServer.BotId)),
            ("GET", ["users", "@me", "guilds"]) => Json(ListServers(request.RequestUri)),
            ("GET", ["oauth2", "applications", "@me"]) => Json(CreateApplication()),
            ("GET", ["voice", "regions"]) => Json(new JsonArray()),
            ("GET", ["gateway", "bot"]) => Json(CreateGatewayInfo()),
            ("GET", ["applications", _, "commands"]) => Json(new JsonArray()),
            ("POST", ["applications", _, "commands"]) => Json(Register(body!.AsObject())),
            ("PUT", ["applications", _, "guilds", _, "commands"]) => Json(new JsonArray([.. body!.AsArray().Select(command => Register(command!.AsObject()))])),
            ("GET", ["guilds", _, "members", string id]) => Json(FakeServer.CreateMember(ulong.Parse(id, CultureInfo.InvariantCulture))),
            ("GET", ["guilds", string id, "roles"]) => Json(FakeServer.CreateRoles(ulong.Parse(id, CultureInfo.InvariantCulture))),
            ("GET", ["channels", string id]) => Json(FakeServer.CreateChannel(ulong.Parse(id, CultureInfo.InvariantCulture))),
            ("POST", ["users", "@me", "channels"]) => Json(CreateDirectChannel($"{body!["recipient_id"]}")),
            ("POST", ["channels", FakeServer.ClosedChannel, "messages"]) => Refuse(HttpStatusCode.Forbidden, 50013, "Missing Permissions"),
            ("POST", ["channels", FakeServer.ClosedOwner, "messages"]) => Refuse(HttpStatusCode.Forbidden, 50007, "Cannot send messages to this user"),
            ("POST", ["channels", string id, "messages"]) => Json(Send(body!.AsObject(), id)),
            ("GET", ["channels", string id, "messages", string messageId]) => Json(CreateMessage([], id, messageId)),
            ("DELETE", ["channels", _, "messages", string messageId]) => DeleteMessage(messageId),
            ("POST", ["interactions", _, string token, "callback"]) => Acknowledge(token, body!.AsObject(), files),
            ("PATCH", ["webhooks", _, string token, "messages", "@original"]) => AddAnswer(token, body!.AsObject(), files),
            ("GET", ["webhooks", _, _, "messages", "@original"]) => Json(CreateMessage([], FakeServer.ToText(FakeServer.GeneralChannelId), CreateId())),
            ("DELETE", ["webhooks", _, string token, "messages", "@original"]) => DeleteAnswer(token),
            ("POST", ["webhooks", _, string token]) => AddAnswer(token, body!.AsObject(), files),
            _ => RefuseUnknown(request)
        };
    }

    /// <summary>
    /// Reads the JSON of a request, which stands in one field of the form when the library could also send files.
    /// </summary>
    private static async Task<JsonNode?> ReadBodyAsync(HttpContent? content, CancellationToken cancellationToken)
    {
        HttpContent? json = (content is MultipartFormDataContent form)
            ? form.First(static part => string.Equals(part.Headers.ContentDisposition?.Name?.Trim('"'), "payload_json", StringComparison.Ordinal))
            : content;

        if (json is null)
            return null;

        string text = await json.ReadAsStringAsync(cancellationToken);

        return (text.Length is 0) ? null : JsonNode.Parse(text);
    }

    private static async Task<IReadOnlyDictionary<string, byte[]>> ReadFilesAsync(HttpContent? content, CancellationToken cancellationToken)
    {
        Dictionary<string, byte[]> files = [with(StringComparer.Ordinal)];
        if (content is not MultipartFormDataContent form)
            return files;

        foreach (HttpContent part in form.Where(static part => part.Headers.ContentDisposition?.FileName is not null))
        {
            files[part.Headers.ContentDisposition!.FileName!.Trim('"')] = await part.ReadAsByteArrayAsync(cancellationToken);
        }

        return files;
    }

    /// <summary>
    /// Lists the servers of the bot page by page, where each page names the last server of the one before.
    /// </summary>
    private static JsonArray ListServers(Uri? address)
        => (address?.Query.Contains($"after={FakeServer.ToText(FakeServer.ServerId)}", StringComparison.Ordinal) is true)
            ? []
            : [FakeServer.CreateSummary()];

    private static JsonObject CreateApplication()
        => new()
        {
            ["id"] = FakeServer.ToText(FakeServer.BotId),
            ["name"] = "AzzyBot",
            ["description"] = string.Empty,
            ["bot_public"] = false,
            ["bot_require_code_grant"] = false,
            ["verify_key"] = string.Empty,
            ["owner"] = FakeServer.CreateUser(FakeServer.OwnerId)
        };

    private static JsonObject CreateGatewayInfo()
        => new()
        {
            // No such host exists, so a connection that misses the stand-in fails.
            ["url"] = "wss://gateway.invalid",
            ["shards"] = 1,
            ["session_start_limit"] = new JsonObject()
            {
                ["total"] = 1000,
                ["remaining"] = 1000,
                ["reset_after"] = 0,
                ["max_concurrency"] = 1
            }
        };

    private JsonObject Register(JsonObject command)
    {
        JsonObject registered = command.DeepClone().AsObject();
        registered["id"] = CreateId();
        registered["application_id"] = FakeServer.ToText(FakeServer.BotId);
        registered["version"] = CreateId();
        _commands[$"{registered["name"]}"] = registered;

        return registered.DeepClone().AsObject();
    }

    /// <summary>
    /// Opens the channel to a member, which has the number of the member so that no other list is needed.
    /// </summary>
    private static JsonObject CreateDirectChannel(string userId)
        => new()
        {
            ["id"] = userId,
            ["type"] = 1,
            ["recipients"] = new JsonArray(FakeServer.CreateUser(ulong.Parse(userId, CultureInfo.InvariantCulture)))
        };

    private JsonObject Send(JsonObject body, string channelId)
    {
        JsonObject message = CreateMessage(body, channelId, CreateId());
        _sentMessages.Enqueue(message.DeepClone().AsObject());

        return message;
    }

    private static JsonObject CreateMessage(JsonObject body, string channelId, string id)
        => new()
        {
            ["id"] = id,
            ["channel_id"] = channelId,
            ["type"] = 0,
            ["author"] = FakeServer.CreateUser(FakeServer.BotId),
            ["content"] = body["content"]?.DeepClone() ?? string.Empty,
            ["embeds"] = body["embeds"]?.DeepClone() ?? new JsonArray(),
            ["components"] = body["components"]?.DeepClone() ?? new JsonArray(),
            ["timestamp"] = "2026-01-01T00:00:00.000000+00:00",
            ["tts"] = false,
            ["pinned"] = false,
            ["mention_everyone"] = false,
            ["mentions"] = new JsonArray(),
            ["mention_roles"] = new JsonArray(),
            ["attachments"] = new JsonArray()
        };

    private HttpResponseMessage DeleteMessage(string id)
    {
        _deletedMessages.Enqueue(id);

        return new(HttpStatusCode.NoContent);
    }

    private HttpResponseMessage Acknowledge(string token, JsonObject body, IReadOnlyDictionary<string, byte[]> files)
    {
        if (!_interactions.TryGetValue(token, out FakeInteraction? interaction))
            return Refuse(HttpStatusCode.NotFound, 10062, "Unknown interaction");

        if (!interaction.TryAcknowledge())
            return Refuse(HttpStatusCode.BadRequest, 40060, "Interaction has already been acknowledged.");

        // Type 4 is an answer at once, type 8 holds suggestions, and type 5 only promises an answer.
        if ((int)body["type"]! is 4 or 8)
            interaction.SetAnswer(body["data"]!.DeepClone().AsObject(), files, message: []);

        return new(HttpStatusCode.NoContent);
    }

    private HttpResponseMessage AddAnswer(string token, JsonObject body, IReadOnlyDictionary<string, byte[]> files)
    {
        if (!_interactions.TryGetValue(token, out FakeInteraction? interaction) || !interaction.IsAcknowledged)
            return Refuse(HttpStatusCode.NotFound, 10015, "Unknown Webhook");

        JsonObject message = CreateMessage(body, FakeServer.ToText(FakeServer.GeneralChannelId), CreateId());
        interaction.SetAnswer(body.DeepClone().AsObject(), files, message.DeepClone().AsObject());

        return Json(message);
    }

    private HttpResponseMessage DeleteAnswer(string token)
    {
        if (!_interactions.TryGetValue(token, out FakeInteraction? interaction) || !interaction.IsAcknowledged)
            return Refuse(HttpStatusCode.NotFound, 10015, "Unknown Webhook");

        interaction.DeleteResponse();

        return new(HttpStatusCode.NoContent);
    }

    private HttpResponseMessage RefuseUnknown(HttpRequestMessage request)
    {
        // An exception here would make the library repeat the request for ever.
        _unknownRequests.Enqueue($"{request.Method} {request.RequestUri}");

        return Refuse(HttpStatusCode.NotFound, 0, "404: Not Found");
    }

    private static HttpResponseMessage Refuse(HttpStatusCode status, int code, string message)
    {
        JsonObject error = new() { ["code"] = code, ["message"] = message };
        HttpResponseMessage response = Json(error);
        response.StatusCode = status;

        return response;
    }

    private static HttpResponseMessage Json(JsonNode content)
        => new(HttpStatusCode.OK) { Content = new StringContent(content.ToJsonString(), Encoding.UTF8, MediaTypeNames.Application.Json) };
}
