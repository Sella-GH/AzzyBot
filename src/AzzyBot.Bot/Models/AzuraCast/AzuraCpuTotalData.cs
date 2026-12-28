using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the total cpu data for an AzuraCast instance.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal record class AzuraCpuTotalData
{
    /// <summary>
    /// The total cpu usage for the server.
    /// </summary>
    public required string Usage { get; init; }

    /// <summary>
    /// The total cpu waiting for io time for the server.
    /// </summary>
    public required string IoWait { get; init; }

    /// <summary>
    /// The total cpu steal time for the server.
    /// </summary>
    public required string Steal { get; init; }
}
