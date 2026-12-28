namespace AzzyBot.Data.Models.General;

/// <summary>
/// What changes in an AzuraCast station, and what stays when it is not set.
/// It is no record, because the text of a record would show the key.
/// </summary>
public sealed class AzuraCastStationUpdate
{
    public int? NewStationId { get; init; }
    public string? ApiKey { get; init; }
    public bool UpdateLastSkipTime { get; init; }
    public bool UpdateLastRequestTime { get; init; }
}
