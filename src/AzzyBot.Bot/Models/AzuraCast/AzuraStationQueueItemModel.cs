using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a queue item from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraStationQueueItemModel
{
    /// <summary>
    /// UNIX timestamp when playback is expected to start.
    /// </summary>
    public required long PlayedAt { get; init; }

    /// <summary>
    /// Duration of the song in seconds
    /// </summary>
    public required double Duration { get; init; }

    /// <summary>
    /// Indicates the playlist that the song was played from, if available, or empty string if not.
    /// </summary>
    public string Playlist { get; init; } = string.Empty;

    /// <summary>
    /// Indicates whether the song is a listener request.
    /// </summary>
    public required bool IsRequest { get; init; }

    /// <summary>
    /// The full data for the song that was played.
    /// </summary>
    public required AzuraSongDataModel Song { get; init; }
}

/// <summary>
/// Represents a detailed queue item from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraStationQueueItemDetailedModel : AzuraStationQueueItemModel
{
    /// <summary>
    /// UNIX timestamp when the AutoDJ is expected to queue the song for playback.
    /// </summary>
    public required int CuedAt { get; init; }
}
