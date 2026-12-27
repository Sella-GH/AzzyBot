using System;

namespace AzzyBot.Data.Enums.General;

/// <summary>
/// What a read of a guild loads with it.
/// </summary>
[Flags]
public enum GuildIncludes
{
    None = 0,
    Preferences = 1,

    /// <summary>
    /// The AzuraCast instance with its stations, and the music streaming.
    /// </summary>
    Modules = 2,
    Everything = Preferences | Modules
}
