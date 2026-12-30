namespace AzzyBot.Data.Models.General;

/// <summary>
/// What changes in the checks of an AzuraCast instance, and what stays when it is not set.
/// </summary>
public sealed record class AzuraCastChecksUpdate
{
    public bool? ServerStatus { get; init; }
    public bool? ServerStatusWhileOffline { get; init; }
    public bool? ServerStatusOnCommand { get; init; }
    public bool? Updates { get; init; }
    public bool? Changelog { get; init; }
    public int? UpdateNotificationCounter { get; init; }
    public bool UpdateLastUpdateCheck { get; init; }
    public bool UpdateLastServerStatusCheck { get; init; }
}
