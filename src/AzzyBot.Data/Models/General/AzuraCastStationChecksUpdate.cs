namespace AzzyBot.Data.Models.General;

/// <summary>
/// What changes in the checks of an AzuraCast station, and what stays when it is not set.
/// </summary>
public sealed record class AzuraCastStationChecksUpdate
{
    public bool? FileChanges { get; init; }
    public bool UpdateLastFileChangesCheck { get; init; }
}
