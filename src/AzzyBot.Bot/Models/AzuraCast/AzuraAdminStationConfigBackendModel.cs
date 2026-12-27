using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the backend configuration for a station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraAdminStationConfigBackendModel
{
    /// <summary>
    /// By default, all playlists are written to Liquidsoap as a backup in case the normal AutoDJ fails. Disable to only write essential playlists to Liquidsoap.
    /// </summary>
    public required bool WritePlaylistsToLiquidsoap { get; set; }
}
