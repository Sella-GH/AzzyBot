using System.Diagnostics.CodeAnalysis;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a mount point.
/// </summary>
[SuppressMessage("Design", "CA1056:URI-like properties should not be strings", Justification = "It is a string and not an uri.")]
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraStationMountModel : AzuraDefaultMountBaseModel
{
    /// <summary>
    /// Full listening URL specific to this mount
    /// </summary>
    public required string Url { get; init; }

    /// <summary>
    /// The listeners that are currently listening to the station.
    /// </summary>
    public required AzuraNowPlayingListenersModel Listeners { get; init; }

    /// <summary>
    /// If the mount is the default mount for the parent station
    /// </summary>
    public required bool IsDefault { get; init; }
}

/// <summary>
/// Represents an HLS mount point.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraHlsMountModel : AzuraDefaultMountBaseModel
{
    /// <summary>
    /// Total number of listeners (unique or not) currently tuned in to this mount
    /// </summary>
    public required int Listeners { get; init; }

    /// <summary>
    /// Links about the mount point
    /// </summary>
    public required AzuraMountLinksBaseModel Links { get; init; }
}

/// <summary>
/// Represents a mount point on an AzuraCast station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraMountModel : AzuraMountBaseModel
{
    /// <summary>
    /// Number of unique listeners currently tuned in to this mount
    /// </summary>
    public required int ListenersUnique { get; init; }

    /// <summary>
    /// Total number of listeners (unique or not) currently tuned in to this mount
    /// </summary>
    public required int ListenersTotal { get; init; }

    /// <summary>
    /// Audio encoding format of broadcasted audio (if known)
    /// </summary>
    [JsonPropertyName("autodj_format")]
    public required string AutoDjFormat { get; init; }

    /// <summary>
    /// Bitrate (kbps) of the broadcasted audio (if known)
    /// </summary>
    [JsonPropertyName("autodj_bitrate")]
    public required int AutoDjBitrate { get; init; }

    /// <summary>
    /// Links about the mount point
    /// </summary>
    public required AzuraMountLinksModel Links { get; init; }
}

/// <summary>
/// Represents a link section of a mount point on an AzuraCast station.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraMountLinksModel : AzuraMountLinksBaseModel
{
    /// <summary>
    /// Full URL to the intro of the mount point
    /// </summary>
    public required string Intro { get; init; }

    /// <summary>
    /// Full listening URL specific to this mount
    /// </summary>
    public required string Listen { get; init; }
}

/// <summary>
/// Represents a base record for a link section of a mount point.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraMountLinksBaseModel
{
    /// <summary>
    /// Full URL to the mount point
    /// </summary>
    public required string Self { get; init; }
}

/// <summary>
/// Represents a base record for a mount point.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraDefaultMountBaseModel : AzuraMountBaseModel
{
    /// <summary>
    /// Bitrate (kbps) of the broadcasted audio (if known)
    /// </summary>
    public required int Bitrate { get; init; }

    /// <summary>
    /// Audio encoding format of broadcasted audio (if known)
    /// </summary>
    public required string Format { get; init; }
}

/// <summary>
/// Represents a base record for a mount point.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraMountBaseModel
{
    /// <summary>
    /// Mount/Remote ID number.
    /// </summary>
    public required int Id { get; init; }

    /// <summary>
    /// Mount point name/URL
    /// </summary>
    public required string Name { get; init; }
}
