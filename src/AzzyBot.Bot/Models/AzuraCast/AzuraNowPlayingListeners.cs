using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the listeners that are currently listening to the station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraNowPlayingListeners
{
    /// <summary>
    /// Total non-unique current listeners
    /// </summary>
    public int Total { get; init; }

    /// <summary>
    /// Total unique current listeners
    /// </summary>
    public int Unique { get; init; }
}
