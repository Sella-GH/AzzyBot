using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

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
