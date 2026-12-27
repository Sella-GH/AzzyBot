using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the configuration for a station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraAdminStationConfigModel
{
    /// <summary>
    /// Station ID
    /// </summary>
    public required int Id { get; set; }

    /// <summary>
    /// The full display name of the station.
    /// </summary>
    public required string Name { get; set; }

    /// <summary>
    /// If set to 'false', prevents the station from broadcasting but leaves it in the database.
    /// </summary>
    public required bool IsEnabled { get; set; }

    /// <summary>
    /// An object containing station-specific backend configuration
    /// </summary>
    public required AzuraAdminStationConfigBackendModel BackendConfig { get; set; }

    /// <summary>
    /// Whether listeners can request songs to play on this station.
    /// </summary>
    public required bool EnableRequests { get; set; }

    /// <summary>
    /// This specifies the minimum time (in minutes) between a song playing on the radio and being available to request again.
    /// AzuraCast returns <see langword="null"/> when the field is empty, and <see langword="null"/> and 0 both mean no threshold.
    /// </summary>
    public int? RequestThreshold { get; set; }
}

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
