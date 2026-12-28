namespace AzzyBot.Data.Models.General;

/// <summary>
/// What changes in an AzuraCast station and its preferences, and what stays when it is not set.
/// It is no record, because the text of a record would show the key.
/// </summary>
public sealed class AzuraCastStationUpdate
{
    public int? NewStationId { get; init; }
    public string? ApiKey { get; init; }
    public ulong? StationAdminRoleId { get; init; }
    public ulong? StationDjRoleId { get; init; }
    public ulong? FileUploadChannelId { get; init; }
    public string? FileUploadPath { get; init; }
    public ulong? RequestsChannelId { get; init; }
    public bool? ShowPlaylistInNowPlaying { get; init; }
    public bool UpdateLastSkipTime { get; init; }
    public bool UpdateLastRequestTime { get; init; }
}
