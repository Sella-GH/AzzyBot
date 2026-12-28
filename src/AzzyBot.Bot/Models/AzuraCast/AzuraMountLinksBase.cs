using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a base record for a link section of a mount point.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraMountLinksBase
{
    /// <summary>
    /// Full URL to the mount point
    /// </summary>
    public required string Self { get; init; }
}
