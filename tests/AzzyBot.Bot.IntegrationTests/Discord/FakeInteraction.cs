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
    private readonly TaskCompletionSource<JsonObject> _change = new(TaskCreationOptions.RunContinuationsAsynchronously);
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

    /// <summary>
    /// Gets the message that shows the answer, which a click on one of its buttons names.
    /// </summary>
    public JsonObject Message { get; private set; } = [];

    /// <summary>
    /// Gets a task that ends with the second answer, which takes the place of the first one.
    /// </summary>
    public Task<JsonObject> Change
        => _change.Task;

    public void DeleteResponse()
        => IsResponseDeleted = true;

    /// <summary>
    /// Keeps the first two answers, and leaves out the ones after them.
    /// </summary>
    /// <param name="answer">What the bot sent.</param>
    /// <param name="files">The files that the bot sent with it.</param>
    /// <param name="message">The message that Discord makes of the answer.</param>
    public void SetAnswer(JsonObject answer, IReadOnlyDictionary<string, byte[]> files, JsonObject message)
    {
        if (_answer.Task.IsCompleted)
        {
            _change.TrySetResult(answer);
            return;
        }

        Files = files;
        Message = message;
        _answer.TrySetResult(answer);
    }

    public async Task<JsonObject> WaitForAnswerAsync(CancellationToken cancellationToken)
        => await _answer.Task.WaitAsync(cancellationToken);
}
