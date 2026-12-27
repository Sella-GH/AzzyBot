using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a system log.
/// </summary>
public sealed record class AzuraSystemLogModel
{
    /// <summary>
    /// The content of the log.
    /// </summary>
    [JsonPropertyName("contents")]
    public required string Content { get; init; }
}
