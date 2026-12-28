using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the disk data for an AzuraCast instance.
/// </summary>
internal record class AzuraDiskData
{
    /// <summary>
    /// The total disk space for the server.
    /// </summary>
    [JsonPropertyName("total_readable")]
    public required string Total { get; init; }

    /// <summary>
    /// The free disk space for the server.
    /// </summary>
    [JsonPropertyName("free_readable")]
    public required string Free { get; init; }

    /// <summary>
    /// The used disk space for the server.
    /// </summary>
    [JsonPropertyName("used_readable")]
    public required string Used { get; init; }
}
