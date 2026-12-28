using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the transmission data for an AzuraCast instance.
/// </summary>
internal sealed record class AzuraTransmissionData
{
    /// <summary>
    /// The speed of the transmission.
    /// </summary>
    [JsonPropertyName("speed_readable")]
    public required string Speed { get; init; }
}
