using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a system log.
/// </summary>
internal sealed record class AzuraSystemLog
{
    /// <summary>
    /// The content of the log.
    /// </summary>
    [JsonPropertyName("contents")]
    public required string Content { get; init; }
}
