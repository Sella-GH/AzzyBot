using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the currently playing song on the station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraNowPlayingModel : AzuraStationQueueItemModel
{
    /// <summary>
    /// Elapsed time of the song's playback since it started.
    /// </summary>
    public required int Elapsed { get; init; }
}
