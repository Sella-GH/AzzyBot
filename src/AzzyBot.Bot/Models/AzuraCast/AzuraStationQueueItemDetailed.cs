using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a detailed queue item from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraStationQueueItemDetailed : AzuraStationQueueItem
{
    /// <summary>
    /// UNIX timestamp when the AutoDJ is expected to queue the song for playback.
    /// </summary>
    public required int CuedAt { get; init; }
}
