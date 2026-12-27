using System.Text.Json.Serialization;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents a playlist from AzuraCast.
/// </summary>
[JsonNamingPolicy(JsonKnownNamingPolicy.SnakeCaseLower)]
public sealed record class AzuraPlaylistModel
{
    /// <summary>
    /// The name of the playlist.
    /// </summary>
    public string Name { get; init; } = string.Empty;

    /// <summary>
    /// Whether the playlist is enabled.
    /// </summary>
    public bool IsEnabled { get; init; }

    /// <summary>
    /// Whether the playlist content is included in requests.
    /// </summary>
    public bool IncludeInRequests { get; init; }

    /// <summary>
    /// The ID of the playlist.
    /// </summary>
    public int Id { get; init; }

    /// <summary>
    /// The short name of the playlist.
    /// </summary>
    public string ShortName { get; init; } = string.Empty;

    /// <summary>
    /// A collection of links for the playlist.
    /// </summary>
    public AzuraPlaylistLinkModel Links { get; init; } = new();
}
