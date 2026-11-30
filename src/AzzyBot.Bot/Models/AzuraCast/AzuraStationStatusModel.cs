using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the status of an AzuraCast station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraStationStatusModel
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
