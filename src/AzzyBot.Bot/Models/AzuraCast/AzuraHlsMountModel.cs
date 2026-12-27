using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents an HLS mount point.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraHlsMountModel : AzuraDefaultMountBaseModel
{
    /// <summary>
    /// Total number of listeners (unique or not) currently tuned in to this mount
    /// </summary>
    public required int Listeners { get; init; }

    /// <summary>
    /// Links about the mount point
    /// </summary>
    public required AzuraMountLinksBaseModel Links { get; init; }
}
