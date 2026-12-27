using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the partial but not full data for a song from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraSongAdvancedDataModel : AzuraSongBasicDataModel
{
    /// <summary>
    /// A unique identifier associated with this record.
    /// </summary>
    public string UniqueId { get; set; } = string.Empty;

    /// <summary>
    /// The song's 32-character unique identifier hash
    /// </summary>
    [JsonPropertyName("id")]
    public required string SongId { get; init; } = string.Empty;

    /// <summary>
    /// The song title, usually "Artist - Title"
    /// </summary>
    public required string Text { get; set; } = string.Empty;

    /// <summary>
    /// URL to the album artwork (if available).
    /// </summary>
    public required string Art { get; set; } = string.Empty;
}
