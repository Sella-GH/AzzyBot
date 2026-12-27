using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the hardware stats for an AzuraCast instance.
/// </summary>
public sealed record class AzuraHardwareStatsModel
{
    /// <summary>
    /// The ping to the server.
    /// </summary>
    public long Ping { get; set; }

    /// <summary>
    /// The server's cpu data.
    /// </summary>
    [JsonPropertyName("cpu")]
    public required AzuraCpuData Cpu { get; init; }

    /// <summary>
    /// The server's memory data.
    /// </summary>
    [JsonPropertyName("memory")]
    public required AzuraMemoryData Memory { get; init; }

    /// <summary>
    /// The server's disk data.
    /// </summary>
    [JsonPropertyName("disk")]
    public required AzuraDiskData Disk { get; init; }

    /// <summary>
    /// A list of the server's network data.
    /// </summary>
    [JsonPropertyName("network")]
    public required IReadOnlyList<AzuraNetworkData> Network { get; init; }
}
