using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the system logs available.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraSystemLogs
{
    /// <summary>
    /// The list of logs available.
    /// </summary>
    public required IReadOnlyList<AzuraSystemLogEntry> Logs { get; init; }
}
