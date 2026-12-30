using System;

namespace AzzyBot.Data.Enums.General;

/// <summary>
/// What a read of an AzuraCast station loads with it.
/// </summary>
[Flags]
public enum AzuraCastStationIncludes
{
    None = 0,
    Checks = 1,
    Preferences = 2,
    Requests = 4,
    Instance = 8,
    InstancePreferences = 16,
    InstanceGuild = 32
}
