using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a station on an AzuraCast instance.
/// </summary>
[SuppressMessage("Design", "CA1056:URI-like properties should not be strings", Justification = "It is a string and not an uri.")]
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraStationModel
{
    /// <summary>
    /// Station ID
    /// </summary>
    public required int Id { get; init; }

    /// <summary>
    /// Station name
    /// </summary>
    public required string Name { get; init; }

    /// <summary>
    /// Station "short code", used for URL and folder paths
    /// </summary>
    public required string Shortcode { get; init; }

    /// <summary>
    /// If the station is public (i.e. should be shown in listings of all stations)
    /// </summary>
    public required bool IsPublic { get; init; }

    /// <summary>
    /// A list of all the station's mounts
    /// </summary>
    public required IReadOnlyList<AzuraStationMountModel> Mounts { get; init; }

    /// <summary>
    /// If the station has HLS streaming enabled.
    /// </summary>
    public required bool HlsEnabled { get; set; }

    /// <summary>
    /// If the HLS stream should be the default one for the station.
    /// </summary>
    public required bool HlsIsDefault { get; set; }

    /// <summary>
    /// The full URL to listen to the HLS stream for the station.
    /// </summary>
    public string? HlsUrl { get; init; }
}
