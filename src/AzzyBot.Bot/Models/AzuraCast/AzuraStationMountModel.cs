using System.Diagnostics.CodeAnalysis;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a mount point.
/// </summary>
[SuppressMessage("Design", "CA1056:URI-like properties should not be strings", Justification = "It is a string and not an uri.")]
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraStationMountModel : AzuraDefaultMountBaseModel
{
    /// <summary>
    /// Full listening URL specific to this mount
    /// </summary>
    public required string Url { get; init; }

    /// <summary>
    /// The listeners that are currently listening to the station.
    /// </summary>
    public required AzuraNowPlayingListenersModel Listeners { get; init; }

    /// <summary>
    /// If the mount is the default mount for the parent station
    /// </summary>
    public required bool IsDefault { get; init; }
}
