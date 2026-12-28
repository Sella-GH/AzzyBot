using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the cpu data for an AzuraCast instance.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraCpuData
{
    /// <summary>
    /// The total cpu data for the server.
    /// </summary>
    public required AzuraCpuTotalData Total { get; init; }

    /// <summary>
    /// The cpu data per core for the server.
    /// </summary>
    public required IReadOnlyList<AzuraCoreData> Cores { get; init; }

    /// <summary>
    /// The load data for the server.
    /// </summary>
    public required IReadOnlyList<double> Load { get; init; }
}
