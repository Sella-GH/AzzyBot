namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Represents the (custom made) state of a playlist.
/// </summary>
internal sealed record class AzuraPlaylistState
{
    /// <summary>
    /// The name of the playlist.
    /// </summary>
    public string PlaylistName { get; init; }

    /// <summary>
    /// Whether the playlist is enabled or not.
    /// </summary>
    public bool PlaylistState { get; init; }

    public AzuraPlaylistState(string playlistName, bool playlistState)
    {
        PlaylistName = playlistName;
        PlaylistState = playlistState;
    }
}
