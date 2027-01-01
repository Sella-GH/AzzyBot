using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

namespace AzzyBot.Bot.IntegrationTests.Discord;

/// <summary>
/// One command that was sent to the bot, with what the bot answered.
/// </summary>
internal sealed class FakeInteraction
{
    private readonly TaskCompletionSource<JsonObject> _answer = new(TaskCreationOptions.RunContinuationsAsynchronously);
    private int _acknowledged;

    public bool IsAcknowledged
        => Volatile.Read(ref _acknowledged) is not 0;

    /// <summary>
    /// Returns <see langword="false"/> when the bot has already acknowledged the command, which Discord refuses.
    /// </summary>
    public bool TryAcknowledge()
        => Interlocked.Exchange(ref _acknowledged, 1) is 0;

    public void SetAnswer(JsonObject message)
        => _answer.TrySetResult(message);

    public async Task<JsonObject> WaitForAnswerAsync(CancellationToken cancellationToken)
        => await _answer.Task.WaitAsync(cancellationToken);
}
