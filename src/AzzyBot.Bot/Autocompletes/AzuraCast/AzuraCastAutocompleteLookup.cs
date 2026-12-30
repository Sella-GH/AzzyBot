using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Bot.Extensions.AzuraCast;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Trees;

using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

/// <summary>
/// Reads what an autocomplete needs of AzuraCast.
/// An autocomplete cannot answer with a message, so only the log says that something is not there.
/// </summary>
internal static class AzuraCastAutocompleteLookup
{
    /// <summary>
    /// Reads the station that the user chose in the option before this one, or <see langword="null"/> when none is chosen yet.
    /// </summary>
    public static int? ReadStationOption(AutoCompleteContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        object? value = context.Options.SingleOrDefault(static o => string.Equals(o.Name, CommandContextExtensions.StationOptionName, StringComparison.Ordinal))?.Value;

        return (value is null) ? null : Convert.ToInt32(value, CultureInfo.InvariantCulture);
    }

    /// <summary>
    /// Says whether the member may run the command of this autocomplete on the station, so that nobody else gets suggestions.
    /// </summary>
    public static Task<bool> IsAllowedAsync(AutoCompleteContext context, int? stationId)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        AzuraCastDiscordPermissionCheck check = ActivatorUtilities.CreateInstance<AzuraCastDiscordPermissionCheck>(context.ServiceProvider);

        return IsAllowedAsync(check, context.Command, context.Guild.Id, stationId, context.Member.Roles.Select(static r => r.Id).ToHashSet());
    }

    /// <summary>
    /// Asks the check with the permissions that the command carries. A command without them is open to everyone.
    /// </summary>
    public static Task<bool> IsAllowedAsync(AzuraCastDiscordPermissionCheck check, Command command, ulong guildId, int? stationId, IReadOnlySet<ulong> memberRoleIds)
    {
        ArgumentNullException.ThrowIfNull(check);
        ArgumentNullException.ThrowIfNull(command);
        ArgumentNullException.ThrowIfNull(memberRoleIds);

        return IsAllowedCoreAsync(check, command, guildId, stationId, memberRoleIds);
    }

    /// <summary>
    /// Returns the stations of the instance on which the member may run the command of this autocomplete.
    /// </summary>
    /// <param name="context">The context of the autocomplete.</param>
    /// <param name="azuraCast">The instance with its preferences, its stations and their preferences.</param>
    public static IReadOnlyList<AzuraCastStationEntity> FindAllowedStations(AutoCompleteContext context, AzuraCastEntity azuraCast)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return FindAllowedStations(context.Command, azuraCast, context.Member.Roles.Select(static r => r.Id).ToHashSet());
    }

    /// <summary>
    /// Returns the stations of the instance on which the member may run the command.
    /// </summary>
    /// <param name="command">The command, whose permissions decide.</param>
    /// <param name="azuraCast">The instance with its preferences, its stations and their preferences.</param>
    /// <param name="memberRoleIds">The roles of the member.</param>
    public static IReadOnlyList<AzuraCastStationEntity> FindAllowedStations(Command command, AzuraCastEntity azuraCast, IReadOnlySet<ulong> memberRoleIds)
    {
        ArgumentNullException.ThrowIfNull(command);
        ArgumentNullException.ThrowIfNull(azuraCast);
        ArgumentNullException.ThrowIfNull(memberRoleIds);

        IReadOnlyList<AzuraCastDiscordPermission>? permissions = ReadPermissions(command);

        return [.. azuraCast.Stations.Where(s => permissions is null || AzuraCastDiscordPermissionCheck.IsAllowed(permissions, azuraCast.Preferences, s, memberRoleIds))];
    }

    public static Task<AzuraCastEntity?> ReadInstanceAsync(IDbActions dbActions, ILogger logger, ulong guildId, AzuraCastIncludes includes = AzuraCastIncludes.None)
    {
        ArgumentNullException.ThrowIfNull(dbActions);
        ArgumentNullException.ThrowIfNull(logger);

        return ReadInstanceCoreAsync(dbActions, logger, guildId, includes);
    }

    /// <summary>
    /// Reads the station with its instance, and the preferences and the guild of the instance.
    /// </summary>
    public static Task<AzuraCastStationEntity?> ReadStationAsync(IDbActions dbActions, ILogger logger, ulong guildId, int stationId)
    {
        ArgumentNullException.ThrowIfNull(dbActions);
        ArgumentNullException.ThrowIfNull(logger);

        return ReadStationCoreAsync(dbActions, logger, guildId, stationId);
    }

    private static async Task<bool> IsAllowedCoreAsync(AzuraCastDiscordPermissionCheck check, Command command, ulong guildId, int? stationId, IReadOnlySet<ulong> memberRoleIds)
    {
        IReadOnlyList<AzuraCastDiscordPermission>? permissions = ReadPermissions(command);

        return permissions is null || await check.CheckPermissionsAsync(permissions, guildId, stationId, memberRoleIds) is null;
    }

    /// <summary>
    /// Returns <see langword="null"/> for a command without the permission check, which is open to everyone.
    /// </summary>
    private static IReadOnlyList<AzuraCastDiscordPermission>? ReadPermissions(Command command)
        => command.Attributes.OfType<AzuraCastDiscordPermissionCheckAttribute>().FirstOrDefault()?.Permissions;

    private static async Task<AzuraCastEntity?> ReadInstanceCoreAsync(IDbActions dbActions, ILogger logger, ulong guildId, AzuraCastIncludes includes)
    {
        AzuraCastEntity? azuraCast = await dbActions.ReadAzuraCastAsync(guildId, includes);
        if (azuraCast is null)
            logger.DatabaseAzuraCastNotFound(guildId);

        return azuraCast;
    }

    private static async Task<AzuraCastStationEntity?> ReadStationCoreAsync(IDbActions dbActions, ILogger logger, ulong guildId, int stationId)
    {
        AzuraCastStationEntity? station = await dbActions.ReadAzuraCastStationAsync(guildId, stationId, AzuraCastStationIncludes.Instance | AzuraCastStationIncludes.InstancePreferences | AzuraCastStationIncludes.InstanceGuild);
        if (station is null)
            logger.DatabaseAzuraCastStationNotFound(guildId, 0, stationId);

        return station;
    }
}
