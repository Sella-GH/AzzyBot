using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a listener record from an AzuraCast station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraStationListenerModel
{
    /// <summary>
    /// The listener's IP address
    /// </summary>
    public string Ip { get; init; } = string.Empty;

    /// <summary>
    /// The listener's HTTP User-Agent
    /// </summary>
    public string UserAgent { get; init; } = string.Empty;

    /// <summary>
    /// The display name of the mount point.
    /// </summary>
    public string MountName { get; init; } = string.Empty;
}
