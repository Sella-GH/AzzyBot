using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the system logs available.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraSystemLogsModel
{
    /// <summary>
    /// The list of logs available.
    /// </summary>
    public required IReadOnlyList<AzuraSystemLogEntryModel> Logs { get; init; }
}
