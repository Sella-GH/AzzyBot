using System;

namespace AzzyBot.Data.Models.General;

/// <summary>
/// What changes in a guild, and what stays when it is not set.
/// </summary>
public sealed record class GuildUpdate
{
    public bool UpdateLastPermissionCheck { get; init; }
    public DateTimeOffset? ReminderLeaveDate { get; init; }
    public bool? LegalsAccepted { get; init; }
}
