using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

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
