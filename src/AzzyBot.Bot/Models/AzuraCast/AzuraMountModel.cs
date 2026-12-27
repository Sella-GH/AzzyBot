using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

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
