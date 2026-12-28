using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the detailed data for a media file from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraFileDetails : AzuraFile
{
    /// <summary>
    /// A list of all the playlists the media file is in.
    /// </summary>
    public required IReadOnlyList<AzuraFilePlaylist> Playlists { get; init; }

    /// <summary>
    /// The song genre
    /// </summary>
    public string? Genre { get; init; }

    /// <summary>
    /// The International Standard Recording Code (ISRC) of the file.
    /// </summary>
    public string? Isrc { get; init; }
}
