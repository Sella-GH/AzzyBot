using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the live information for the station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraNowPlayingLiveModel
{
    /// <summary>
    /// Whether the stream is known to currently have a live DJ.
    /// </summary>
    public required bool IsLive { get; init; }

    /// <summary>
    /// The current active streamer/DJ, if one is available.
    /// </summary>
    public string StreamerName { get; init; } = string.Empty;

    /// <summary>
    /// The start timestamp of the current broadcast, if one is available.
    /// </summary>
    public long? BroadcastStart { get; init; }

    /// <summary>
    /// URL to the streamer artwork (if available).
    /// </summary>
    public string? Art { get; init; }
}
