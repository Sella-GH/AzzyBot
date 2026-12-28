using System;
using System.Collections.Generic;
using System.Linq;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.AzuraCast;

/// <summary>
/// Decides whether a station of an instance may get a number.
/// </summary>
internal static class AzuraCastStationNumberChange
{
    /// <summary>
    /// Returns <see langword="null"/> when the member may give a station this number, and otherwise the answer that says why not.
    /// </summary>
    /// <param name="azuraCast">The instance with its preferences and its stations.</param>
    /// <param name="newNumber">The number that the station shall get.</param>
    /// <param name="memberRoleIds">The roles of the member.</param>
    public static string? FindRefusal(AzuraCastEntity azuraCast, int newNumber, IReadOnlySet<ulong> memberRoleIds)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);
        ArgumentNullException.ThrowIfNull(memberRoleIds);

        if (!AzuraCastDiscordPermissionCheck.IsInstanceAdmin(azuraCast.Preferences, memberRoleIds))
            return AzuraCastPermissionReply.Build(AzuraCastPermissionCheckTextConstants.Instance, azuraCast);

        return FindNumberRefusal(azuraCast, newNumber);
    }

    /// <summary>
    /// Returns <see langword="null"/> when a station of the instance may get this number, and otherwise the answer that says why not.
    /// </summary>
    /// <param name="azuraCast">The instance with its stations.</param>
    /// <param name="number">The number that a station shall get.</param>
    public static string? FindNumberRefusal(AzuraCastEntity azuraCast, int number)
    {
        ArgumentNullException.ThrowIfNull(azuraCast);

        if (number is < 1)
            return GeneralTextConstants.ConfigStationNumberTooLow;

        return (azuraCast.Stations.Any(s => s.StationId == number))
            ? GeneralTextConstants.ConfigStationNumberTaken
            : null;
    }
}
