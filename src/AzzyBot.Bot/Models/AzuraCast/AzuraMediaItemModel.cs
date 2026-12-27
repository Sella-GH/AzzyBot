using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the basic data for a song from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraMediaItemModel
{
    /// <summary>
    /// The song item.
    /// </summary>
    public required AzuraSongBasicDataModel Media { get; init; }
}
