using System;

namespace AzzyBot.Data.Enums.General;

/// <summary>
/// What a read of an AzuraCast instance loads with it.
/// </summary>
[Flags]
public enum AzuraCastIncludes
{
    None = 0,
    Checks = 1,
    Preferences = 2,
    Stations = 4,

    /// <summary>
    /// The checks of the stations, only together with <see cref="Stations"/>.
    /// </summary>
    StationChecks = 8,

    /// <summary>
    /// The preferences of the stations, only together with <see cref="Stations"/>.
    /// </summary>
    StationPreferences = 16,
    Guild = 32
}
