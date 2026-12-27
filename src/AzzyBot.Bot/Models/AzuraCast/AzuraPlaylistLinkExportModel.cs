using System;
using System.Text.Json.Serialization;

using AzzyBot.Bot.Resources;

namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the export links for a playlist.
/// </summary>
public sealed record class AzuraPlaylistLinkExportModel
{
    /// <summary>
    /// The PLS export link for the playlist.
    /// </summary>
    [JsonPropertyName("pls")]
    public Uri PLS { get; init; } = new(UriStrings.GitHubUri);

    /// <summary>
    /// The M3U export link for the playlist.
    /// </summary>
    [JsonPropertyName("m3u")]
    public Uri M3U { get; init; } = new(UriStrings.GitHubUri);
}
