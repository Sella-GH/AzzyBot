using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the status of an AzuraCast station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraStationStatus
{
    /// <summary>
    /// Whether the station backend service is running.
    /// </summary>
    public bool BackendRunning { get; init; }

    /// <summary>
    /// Whether the station frontend service is running.
    /// </summary>
    public bool FrontendRunning { get; init; }
}
