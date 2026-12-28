using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the data for the currently playing song on the station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraNowPlayingData
{
    /// <summary>
    /// The station that is currently playing music.
    /// </summary>
    public required AzuraStation Station { get; init; }

    /// <summary>
    /// The current song that is playing.
    /// </summary>
    public required AzuraNowPlaying NowPlaying { get; init; }

    /// <summary>
    /// The listeners that are currently listening to the station.
    /// </summary>
    public required AzuraNowPlayingListeners Listeners { get; init; }

    /// <summary>
    /// The live information for the station.
    /// </summary>
    public required AzuraNowPlayingLive Live { get; init; }

    /// <summary>
    /// Whether the stream is currently online.
    /// </summary>
    public required bool IsOnline { get; init; }
}
