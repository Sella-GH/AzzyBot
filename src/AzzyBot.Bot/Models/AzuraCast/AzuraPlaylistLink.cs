using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the links for a playlist.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraPlaylistLink
{
    /// <summary>
    /// The export links for the playlist.
    /// </summary>
    public AzuraPlaylistLinkExport Export { get; init; } = new();
}
