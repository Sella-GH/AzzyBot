using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a playlist that a media file is in.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraFilesPlaylistModel
{
    /// <summary>
    /// The playlist ID
    /// </summary>
    public required int Id { get; init; }
}
