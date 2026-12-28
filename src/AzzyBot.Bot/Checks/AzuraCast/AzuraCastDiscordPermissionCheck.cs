using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Bot.Extensions.AzuraCast;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Checks.AzuraCast;

/// <summary>
/// Fails a command whose user has none of the roles that its permissions stand for, and returns a message.
/// </summary>
internal sealed class AzuraCastDiscordPermissionCheck(ILogger<AzuraCastDiscordPermissionCheck> logger, IDbActions dbActions) : IContextCheck<AzuraCastDiscordPermissionCheckAttribute>
{
    private readonly ILogger<AzuraCastDiscordPermissionCheck> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;

    public ValueTask<string?> ExecuteCheckAsync(AzuraCastDiscordPermissionCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(attribute);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return ExecuteCheckCoreAsync(attribute, context, context.Guild, context.Member);
    }

    private async ValueTask<string?> ExecuteCheckCoreAsync(AzuraCastDiscordPermissionCheckAttribute attribute, CommandContext context, DiscordGuild guild, DiscordMember member)
    {
        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        return await CheckPermissionsAsync(attribute.Permissions, guild.Id, context.ReadStationOption(), member.Roles.Select(static r => r.Id).ToHashSet());
    }

    /// <summary>
    /// Returns <see langword="null"/> when a member with these roles may run a command on the station, and otherwise why not.
    /// </summary>
    /// <param name="permissions">The permissions of the command, of which one is enough.</param>
    /// <param name="guildId">The server of the command.</param>
    /// <param name="stationId">The number of the station that the command names, or <see langword="null"/> when it names none. Then only the admins of the instance pass.</param>
    /// <param name="memberRoleIds">The roles of the member.</param>
    public Task<string?> CheckPermissionsAsync(IReadOnlyList<AzuraCastDiscordPermission> permissions, ulong guildId, int? stationId, IReadOnlySet<ulong> memberRoleIds)
    {
        ArgumentNullException.ThrowIfNull(permissions);
        ArgumentOutOfRangeException.ThrowIfZero(permissions.Count, nameof(permissions));
        ArgumentNullException.ThrowIfNull(memberRoleIds);

        return CheckPermissionsCoreAsync(permissions, guildId, stationId, memberRoleIds);
    }

    private async Task<string?> CheckPermissionsCoreAsync(IReadOnlyList<AzuraCastDiscordPermission> permissions, ulong guildId, int? stationId, IReadOnlySet<ulong> memberRoleIds)
    {
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId, AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationPreferences);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guildId);
            return AzuraCastPermissionCheckTextConstants.AzuraCastIsNull;
        }

        // A command of the instance admins alone may name a station that is not stored yet.
        AzuraCastStationEntity? station = null;
        if (stationId is not null && permissions.Any(static p => p is not AzuraCastDiscordPermission.InstanceAdminGroup))
        {
            station = azuraCast.Stations.SingleOrDefault(o => o.StationId == stationId);
            if (station is null)
            {
                _logger.DatabaseAzuraCastStationNotFound(guildId, azuraCast.Id, stationId.Value);
                return AzuraCastPermissionCheckTextConstants.StationIsNull;
            }
        }

        return CheckRoles(permissions, azuraCast.Preferences, station, memberRoleIds);
    }

    /// <summary>
    /// Says whether one of these roles is the role of the admins of the instance.
    /// </summary>
    public static bool IsInstanceAdmin(AzuraCastPreferencesEntity instance, IReadOnlySet<ulong> memberRoleIds)
    {
        ArgumentNullException.ThrowIfNull(instance);
        ArgumentNullException.ThrowIfNull(memberRoleIds);

        return memberRoleIds.Contains(instance.InstanceAdminRoleId);
    }

    /// <summary>
    /// Says whether a member with these roles has one of the permissions on a station that is already read.
    /// </summary>
    /// <param name="permissions">The permissions of the command, of which one is enough.</param>
    /// <param name="instance">The preferences of the instance.</param>
    /// <param name="station">The station with its preferences, or <see langword="null"/> when the command names none. Then only the admins of the instance have a permission.</param>
    /// <param name="memberRoleIds">The roles of the member.</param>
    public static bool IsAllowed(IReadOnlyList<AzuraCastDiscordPermission> permissions, AzuraCastPreferencesEntity instance, AzuraCastStationEntity? station, IReadOnlySet<ulong> memberRoleIds)
    {
        ArgumentNullException.ThrowIfNull(permissions);
        ArgumentNullException.ThrowIfNull(instance);
        ArgumentNullException.ThrowIfNull(memberRoleIds);

        bool isInstanceAdmin = IsInstanceAdmin(instance, memberRoleIds);
        bool isStationAdmin = isInstanceAdmin || (station is not null && memberRoleIds.Contains(station.Preferences.StationAdminRoleId));
        bool isStationDj = isStationAdmin || (station is not null && memberRoleIds.Contains(station.Preferences.StationDjRoleId));

        return permissions.Any(permission => permission switch
        {
            AzuraCastDiscordPermission.InstanceAdminGroup => isInstanceAdmin,
            AzuraCastDiscordPermission.StationAdminGroup => isStationAdmin,
            AzuraCastDiscordPermission.StationDJGroup => isStationDj,
            _ => false
        });
    }

    private string? CheckRoles(IReadOnlyList<AzuraCastDiscordPermission> permissions, AzuraCastPreferencesEntity instance, AzuraCastStationEntity? station, IReadOnlySet<ulong> memberRoleIds)
    {
        if (IsAllowed(permissions, instance, station, memberRoleIds))
            return null;

        AzuraCastDiscordPermission first = permissions[0];
        int stationNumber = station?.StationId ?? 0;
        _logger.AzuraCastDiscordPermission($"{first}");

        return first switch
        {
            AzuraCastDiscordPermission.InstanceAdminGroup => AzuraCastPermissionCheckTextConstants.Instance,
            AzuraCastDiscordPermission.StationAdminGroup => string.Create(CultureInfo.InvariantCulture, $"{AzuraCastPermissionCheckTextConstants.Station}:{stationNumber}"),
            AzuraCastDiscordPermission.StationDJGroup => string.Create(CultureInfo.InvariantCulture, $"{AzuraCastPermissionCheckTextConstants.Dj}:{stationNumber}"),
            _ => AzuraCastPermissionCheckTextConstants.InvalidPermission
        };
    }
}
