using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the basic data for a song from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraMediaItem
{
    /// <summary>
    /// The song item.
    /// </summary>
    public required AzuraSongBasicData Media { get; init; }
}
