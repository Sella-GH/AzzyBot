using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the data for a song that was played on the station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraStationHistoryItemModel : AzuraStationQueueItemModel
{
    /// <summary>
    /// Indicates the current streamer that was connected, if available, or empty string if not.
    /// </summary>
    public string Streamer { get; init; } = string.Empty;

    /// <summary>
    /// Number of listeners when the song playback started.
    /// </summary>
    public required int ListenersStart { get; init; }

    /// <summary>
    /// Number of listeners when song playback ended.
    /// </summary>
    public required int ListenersEnd { get; init; }

    /// <summary>
    /// The sum total change of listeners between the song's start and ending.
    /// </summary>
    public required int DeltaTotal { get; init; }
}
