namespace AzzyBot.Data.Models.General;

/// <summary>
/// What changes in an AzuraCast station, and what stays when it is not set.
/// </summary>
public sealed record class AzuraCastStationUpdate
{
    public int? NewStationId { get; init; }
    public string? ApiKey { get; init; }
    public bool UpdateLastSkipTime { get; init; }
    public bool UpdateLastRequestTime { get; init; }
}
