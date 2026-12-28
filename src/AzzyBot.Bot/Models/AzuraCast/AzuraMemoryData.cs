using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the memory data for an AzuraCast instance.
/// </summary>
internal sealed record class AzuraMemoryData : AzuraDiskData
{
    /// <summary>
    /// The cached memory for the server.
    /// </summary>
    [JsonPropertyName("cached_readable")]
    public required string Cached { get; init; }
}
