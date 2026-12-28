using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents an HLS mount point.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraHlsMount : AzuraDefaultMountBase
{
    /// <summary>
    /// Total number of listeners (unique or not) currently tuned in to this mount
    /// </summary>
    public required int Listeners { get; init; }

    /// <summary>
    /// Links about the mount point
    /// </summary>
    public required AzuraMountLinksBase Links { get; init; }
}
