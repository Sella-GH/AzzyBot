using System;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Channels;
using System.Threading.Tasks;

using DSharpPlus.Net.Gateway;
using DSharpPlus.Net.Gateway.Compression;

namespace AzzyBot.Bot.IntegrationTests.Discord;

/// <summary>
/// Takes the place of the live connection to Discord, and opens no connection at all.
/// </summary>
internal sealed class FakeGateway : ITransportService
{
    private const int NormalClosure = 1000;
    private const int HeartbeatOperation = 1;
    private const int IdentifyOperation = 2;
    private const int HelloOperation = 10;
    private const int HeartbeatAcknowledgedOperation = 11;

    private readonly Channel<byte[]> _frames = Channel.CreateBounded<byte[]>(new BoundedChannelOptions(100) { FullMode = BoundedChannelFullMode.Wait });
    private int _lastSequence;

    public void Initialize(string loggerName, IPayloadDecompressor decompressor)
    {
        // The frames are not compressed, and the log of the library shows what it reads.
    }

    public async ValueTask ConnectAsync(string url, CancellationToken ct = default)
    {
        JsonObject hello = new() { ["heartbeat_interval"] = 40_000 };
        await SendAsync(HelloOperation, hello, ct);
    }

    public async ValueTask<TransportFrame> ReadAsync(CancellationToken ct = default)
    {
        bool hasFrame = await _frames.Reader.WaitToReadAsync(ct);

        return (hasFrame && _frames.Reader.TryRead(out byte[]? frame))
            ? new(frame, WebSocketMessageType.Text)
            : new(NormalClosure, WebSocketMessageType.Close);
    }

    public async ValueTask WriteAsync(ReadOnlyMemory<byte> payload, WebSocketMessageType messageType = WebSocketMessageType.Text)
    {
        JsonNode message = JsonNode.Parse(payload.Span)!;
        switch ((int)message["op"]!)
        {
            case HeartbeatOperation:
                await SendAsync(HeartbeatAcknowledgedOperation, data: null, CancellationToken.None);
                break;

            case IdentifyOperation:
                await DispatchAsync("READY", CreateReady(), CancellationToken.None);
                await DispatchAsync("GUILD_CREATE", FakeServer.CreateServer(), CancellationToken.None);
                break;

            default:
                break;
        }
    }

    public ValueTask DisconnectAsync(WebSocketCloseStatus closeStatus, CancellationToken ct = default)
    {
        _frames.Writer.TryComplete();

        return ValueTask.CompletedTask;
    }

    public void Dispose()
        => _frames.Writer.TryComplete();

    /// <summary>
    /// Sends an event to the bot, as Discord does when something happens.
    /// </summary>
    public async Task DispatchAsync(string name, JsonObject data, CancellationToken cancellationToken)
    {
        JsonObject frame = new()
        {
            ["op"] = 0,
            ["t"] = name,
            ["s"] = Interlocked.Increment(ref _lastSequence),
            ["d"] = data
        };

        await _frames.Writer.WriteAsync(Encoding.UTF8.GetBytes(frame.ToJsonString()), cancellationToken);
    }

    private static JsonObject CreateReady()
    {
        JsonObject server = new() { ["id"] = FakeServer.ToText(FakeServer.ServerId), ["unavailable"] = true };

        return new()
        {
            ["v"] = 10,
            ["user"] = FakeServer.CreateUser(FakeServer.BotId),
            ["guilds"] = new JsonArray(server),
            ["private_channels"] = new JsonArray(),
            ["session_id"] = "trial",
            ["resume_gateway_url"] = "wss://gateway.invalid"
        };
    }

    private async Task SendAsync(int operation, JsonObject? data, CancellationToken cancellationToken)
    {
        JsonObject frame = new() { ["op"] = operation, ["d"] = data };

        await _frames.Writer.WriteAsync(Encoding.UTF8.GetBytes(frame.ToJsonString()), cancellationToken);
    }
}
