using System;
using System.Collections.Generic;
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
    /// Gets a value indicating whether the bot removed its first response, which shows the options of the command to everybody.
    /// </summary>
    public bool IsResponseDeleted { get; private set; }

    /// <summary>
    /// Returns <see langword="false"/> when the bot has already acknowledged the command, which Discord refuses.
    /// </summary>
    public bool TryAcknowledge()
        => Interlocked.Exchange(ref _acknowledged, 1) is 0;

    /// <summary>
    /// Gets the content of each file of the answer by its name.
    /// </summary>
    public IReadOnlyDictionary<string, byte[]> Files { get; private set; } = new Dictionary<string, byte[]>(StringComparer.Ordinal);

    public void DeleteResponse()
        => IsResponseDeleted = true;

    /// <summary>
    /// Keeps the first answer, and leaves out the ones after it.
    /// </summary>
    public void SetAnswer(JsonObject message, IReadOnlyDictionary<string, byte[]> files)
    {
        if (_answer.Task.IsCompleted)
            return;

        Files = files;
        _answer.TrySetResult(message);
    }

    public async Task<JsonObject> WaitForAnswerAsync(CancellationToken cancellationToken)
        => await _answer.Task.WaitAsync(cancellationToken);
}
