using System;
using System.Globalization;
using System.Linq;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Constants;
using AzzyBot.Data.Entities;

namespace AzzyBot.Bot.Services.Discord;

/// <summary>
/// Puts what <see cref="AzuraCastDiscordPermissionCheck"/> returned into words for the user.
/// </summary>
internal static class AzuraCastPermissionReply
{
    /// <summary>
    /// Builds the answer, which names the role to contact.
    /// </summary>
    /// <param name="checkMessage">The text that the check returned.</param>
    /// <param name="azuraCast">The instance with its preferences, its stations and their preferences.</param>
    public static string Build(string checkMessage, AzuraCastEntity azuraCast)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(checkMessage);
        ArgumentNullException.ThrowIfNull(azuraCast);

        if (string.Equals(checkMessage, AzuraCastPermissionCheckTextConstants.StationIsNull, StringComparison.Ordinal))
            return GeneralTextConstants.StationNotFound;

        // "Station:7" and "DJ:7" name the station whose role the user lacks.
        string[] parts = checkMessage.Split(':');
        AzuraCastStationEntity? station = (parts.Length is 2)
            ? azuraCast.Stations.FirstOrDefault(s => s.StationId == Convert.ToInt32(parts[1], CultureInfo.InvariantCulture))
            : null;

        // Where no station is named or found, the instance admins are the ones to ask.
        ulong roleId = parts[0] switch
        {
            AzuraCastPermissionCheckTextConstants.Station when station is not null => station.Preferences.StationAdminRoleId,
            AzuraCastPermissionCheckTextConstants.Dj when station is { Preferences.StationDjRoleId: 0 } => station.Preferences.StationAdminRoleId,
            AzuraCastPermissionCheckTextConstants.Dj when station is not null => station.Preferences.StationDjRoleId,
            _ => azuraCast.Preferences.InstanceAdminRoleId
        };

        return $"You don't have the required permissions to execute this command!\nPlease contact <@&{roleId}>.";
    }
}
