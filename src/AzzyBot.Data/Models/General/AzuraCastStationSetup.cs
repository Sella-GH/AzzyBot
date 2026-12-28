namespace AzzyBot.Data.Models.General;

/// <summary>
/// The settings of a new AzuraCast station.
/// It is no record, because the text of a record would show the key.
/// </summary>
public sealed class AzuraCastStationSetup
{
    public required int StationId { get; init; }
    public required ulong StationAdminGroup { get; init; }
    public required ulong RequestsId { get; init; }
    public required bool ShowPlaylist { get; init; }
    public required bool FileChanges { get; init; }
    public ulong? FileUploadId { get; init; }
    public string? FileUploadPath { get; init; }
    public string? ApiKey { get; init; }
    public ulong? StationDjGroup { get; init; }
}
