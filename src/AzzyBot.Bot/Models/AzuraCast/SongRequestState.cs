namespace AzzyBot.Bot.Models.AzuraCast;

/// <summary>
/// Why a song can not be requested at the moment.
/// </summary>
internal sealed record class SongRequestState
{
    public required bool IsQueued { get; init; }
    public required bool IsPlayed { get; init; }
}
