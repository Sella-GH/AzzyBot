using System.Text.Json.Serialization;

using Dameng.SepEx;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the full data for a song from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraSongDataModel : AzuraSongAdvancedDataModel
{
    /// <summary>
    /// The song genre.
    /// </summary>
    public string Genre { get; init; } = string.Empty;

    /// <summary>
    /// The International Standard Recording Code (ISRC) of the file.
    /// </summary>
    public string Isrc { get; init; } = string.Empty;

    /// <summary>
    /// Lyrics to the song.
    /// </summary>
    public string Lyrics { get; init; } = string.Empty;
}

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

/// <summary>
/// Represents the basic data for a song from AzuraCast.
/// </summary>
[GenSepParsable]
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public partial record class AzuraSongBasicDataModel
{
    /// <summary>
    /// The song artist.
    /// </summary>
    public required string Artist { get; set; }

    /// <summary>
    /// The song title.
    /// </summary>
    public required string Title { get; set; }

    /// <summary>
    /// The song album.
    /// </summary>
    public string Album { get; set; } = string.Empty;

    /// <summary>
    /// The song duration in seconds.
    /// </summary>
    public int Length { get; set; }
}

/// <summary>
/// Represents the basic data for a song from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraMediaItemModel
{
    /// <summary>
    /// The song item.
    /// </summary>
    public required AzuraSongBasicDataModel Media { get; init; }
}

/// <summary>
/// Represents partial data for a song from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraTrackModel
{
    /// <summary>
    /// A unique identifier associated with this record.
    /// </summary>
    public required string UniqueId { get; init; }

    /// <summary>
    /// The request id of the song.
    /// </summary>
    public required string SongId { get; init; }

    /// <summary>
    /// The song artist.
    /// </summary>
    public required string Artist { get; init; }

    /// <summary>
    /// The song title.
    /// </summary>
    public required string Title { get; init; }
}
