using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a link section of a mount point on an AzuraCast station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraMountLinksModel : AzuraMountLinksBaseModel
{
    /// <summary>
    /// Full URL to the intro of the mount point
    /// </summary>
    public required string Intro { get; init; }

    /// <summary>
    /// Full listening URL specific to this mount
    /// </summary>
    public required string Listen { get; init; }
}
