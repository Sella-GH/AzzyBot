using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a base record for a mount point.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraMountBaseModel
{
    /// <summary>
    /// Mount/Remote ID number.
    /// </summary>
    public required int Id { get; init; }

    /// <summary>
    /// Mount point name/URL
    /// </summary>
    public required string Name { get; init; }
}
