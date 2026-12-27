using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the data for a media file from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public record class AzuraFilesModel
{
    /// <summary>
    /// A unique identifier associated with this record.
    /// </summary>
    public required string UniqueId { get; init; }

    /// <summary>
    /// The media file's 32-character unique song identifier hash
    /// </summary>
    public required string SongId { get; init; }

    /// <summary>
    /// The relative path of the media file.
    /// </summary>
    public required string Path { get; init; }

    /// <summary>
    /// The song artist
    /// </summary>
    public required string Artist { get; init; }

    /// <summary>
    /// The song title
    /// </summary>
    public required string Title { get; init; }

    /// <summary>
    /// The song album
    /// </summary>
    public string? Album { get; init; }

    /// <summary>
    /// The song duration in seconds.
    /// </summary>
    public int Length { get; init; }

    /// <summary>
    /// The formatted song duration (in mm:ss format)
    /// </summary>
    public string LengthText { get; init; } = string.Empty;
}
