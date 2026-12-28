using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a playlist that a media file is in.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
internal sealed record class AzuraFilePlaylist
{
    /// <summary>
    /// The playlist ID
    /// </summary>
    public required int Id { get; init; }
}
