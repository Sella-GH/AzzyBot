using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.AzuraCast;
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
/// Fails a command whose user lacks the permission that the database preferences ask for, and returns a message.
/// </summary>
public class AzuraCastDiscordPermissionCheck(ILogger<AzuraCastDiscordPermissionCheck> logger, IDbActions dbActions) : IContextCheck<AzuraCastDiscordPermissionCheckAttribute>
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

    [SuppressMessage("Style", "IDE0066:Convert switch statement to expression", Justification = "Better reading style")]
    private async ValueTask<string?> ExecuteCheckCoreAsync(AzuraCastDiscordPermissionCheckAttribute attribute, CommandContext context, DiscordGuild guild, DiscordMember member)
    {
        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        int stationId = Convert.ToInt32(context.Arguments.SingleOrDefault(static o => string.Equals(o.Key.Name, "station", StringComparison.Ordinal) && o.Value is not null).Value, CultureInfo.InvariantCulture);
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id, AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationPreferences);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            return AzuraCastPermissionCheckTextConstants.AzuraCastIsNull;
        }

        bool fillStation;
        switch (context.Command.FullName)
        {
            case "azuracast force-cache-refresh":
                fillStation = stationId is not 0;
                break;

            case "azuracast export-playlists":
            case "azuracast start-station":
            case "azuracast station-nowplaying-embed":
            case "azuracast stop-station":
            case "azuracast toggle-song-requests":
            case "config modify-azuracast-station":
            case "config modify-azuracast-station-checks":
            case "config delete-azuracast-station":
            case "dj delete-song-request":
            case "dj skip-song":
            case "dj switch-playlist":
                fillStation = true;
                break;

            default:
                fillStation = false;
                break;
        }

        AzuraCastStationEntity? station = new();
        if (fillStation)
        {
            station = azuraCast.Stations.SingleOrDefault(o => o.StationId == stationId);
            if (station is null)
            {
                _logger.DatabaseAzuraCastStationNotFound(guild.Id, azuraCast.Id, stationId);
                return AzuraCastPermissionCheckTextConstants.StationIsNull;
            }
        }

        string? result = null;
        IReadOnlyList<DiscordRole> guildRoles = await guild.GetRolesAsync();
        IEnumerable<DiscordRole> userRoles = member.Roles;
        foreach (AzuraCastDiscordPermission permission in attribute.Permissions)
        {
            result = CheckPermission(permission, guildRoles, azuraCast, station, [.. userRoles], context.Command.FullName);
            if (result is not null)
                break;
        }

        return result;
    }

    private string? CheckPermission(AzuraCastDiscordPermission permission, IReadOnlyList<DiscordRole> guildRoles, AzuraCastEntity azuraCast, AzuraCastStationEntity station, IReadOnlyList<DiscordRole> userRoles, string commandName)
    {
        bool isInstanceAdmin = userRoles.Contains(guildRoles.FirstOrDefault(r => r.Id == azuraCast.Preferences.InstanceAdminRoleId));
        bool isStationAdmin = false;
        bool isStationDj = false;

        switch (commandName)
        {
            case "azuracast export-playlists":
            case "azuracast force-cache-refresh":
            case "azuracast start-station":
            case "azuracast station-nowplaying-embed":
            case "azuracast stop-station":
            case "azuracast toggle-song-requests":
            case "config modify-azuracast-station":
            case "config modify-azuracast-station-checks":
            case "config delete-azuracast-station":
                isStationAdmin = userRoles.Contains(guildRoles.FirstOrDefault(r => r.Id == station.Preferences.StationAdminRoleId));
                break;

            case "dj delete-song-request":
            case "dj skip-song":
            case "dj switch-playlist":
                isStationDj = userRoles.Contains(guildRoles.FirstOrDefault(r => r.Id == station.Preferences.StationDjRoleId));
                break;

            // This is only needed to suppress unnecessary warnings.
            // Will only be extended as needed.
            case "azuracast force-update-check":
                break;

            default:
                _logger.CommandNotFound(commandName);
                break;
        }

        switch (permission)
        {
            case AzuraCastDiscordPermission.InstanceAdminGroup when isInstanceAdmin:
                return null;

            case AzuraCastDiscordPermission.StationAdminGroup when (isInstanceAdmin || isStationAdmin):
                return null;

            case AzuraCastDiscordPermission.StationDJGroup when (isInstanceAdmin || isStationAdmin || isStationDj):
                return null;

            case AzuraCastDiscordPermission.InstanceAdminGroup:
                _logger.AzuraCastDiscordPermission(nameof(AzuraCastDiscordPermission.InstanceAdminGroup));
                return AzuraCastPermissionCheckTextConstants.Instance;

            case AzuraCastDiscordPermission.StationAdminGroup:
                _logger.AzuraCastDiscordPermission(nameof(AzuraCastDiscordPermission.StationAdminGroup));
                return string.Create(CultureInfo.InvariantCulture, $"{AzuraCastPermissionCheckTextConstants.Station}:{station.StationId}");

            case AzuraCastDiscordPermission.StationDJGroup:
                _logger.AzuraCastDiscordPermission(nameof(AzuraCastDiscordPermission.StationDJGroup));
                return string.Create(CultureInfo.InvariantCulture, $"{AzuraCastPermissionCheckTextConstants.Dj}:{station.StationId}");

            default:
                _logger.AzuraCastDiscordPermission(AzuraCastPermissionCheckTextConstants.InvalidPermission);
                return AzuraCastPermissionCheckTextConstants.InvalidPermission;
        }
    }
}
