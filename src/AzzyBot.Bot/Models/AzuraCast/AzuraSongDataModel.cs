using System.Text.Json.Serialization;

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
