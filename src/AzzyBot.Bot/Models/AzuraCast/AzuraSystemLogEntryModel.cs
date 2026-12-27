using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a system log entry.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraSystemLogEntryModel
{
    /// <summary>
    /// The name of the log.
    /// </summary>
    public required string Name { get; init; }

    /// <summary>
    /// The internal name (key) of the log.
    /// </summary>
    public required string Key { get; init; }
}
