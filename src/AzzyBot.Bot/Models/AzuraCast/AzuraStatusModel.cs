using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the status of the AzuraCast instance.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraStatusModel
{
    /// <summary>
    /// Whether the service is online or not (should always be true)
    /// </summary>
    public required bool Online { get; init; }
}
