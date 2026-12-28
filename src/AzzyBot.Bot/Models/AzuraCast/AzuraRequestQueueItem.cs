using System;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a song request inside the queue.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraRequestQueueItem
{
    /// <summary>
    /// The timestamp of when the song was requested.
    /// </summary>
    public required DateTimeOffset Timestamp { get; init; }

    /// <summary>
    /// The id of the request in the queue.
    /// </summary>
    public required int Id { get; init; }

    /// <summary>
    /// A portion of data connected to the song requested.
    /// </summary>
    public required AzuraTrack Track { get; init; }
}
