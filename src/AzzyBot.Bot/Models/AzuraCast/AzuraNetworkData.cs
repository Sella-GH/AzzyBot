using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the network data for an AzuraCast instance.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraNetworkData
{
    /// <summary>
    /// The interface name for the network data.
    /// </summary>
    public required string InterfaceName { get; set; }

    /// <summary>
    /// The received data for the network.
    /// </summary>
    public required AzuraTransmissionData Received { get; set; }

    /// <summary>
    /// The transmitted data for the network.
    /// </summary>
    public required AzuraTransmissionData Transmitted { get; set; }
}
