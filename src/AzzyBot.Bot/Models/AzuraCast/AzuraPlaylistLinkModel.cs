using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the links for a playlist.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraPlaylistLinkModel
{
    /// <summary>
    /// The export links for the playlist.
    /// </summary>
    public AzuraPlaylistLinkExportModel Export { get; init; } = new();
}
