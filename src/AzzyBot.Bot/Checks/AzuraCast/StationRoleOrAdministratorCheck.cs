using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

namespace AzzyBot.Bot.Checks.AzuraCast;

/// <summary>
/// Fails a command that names no station, unless its user is an administrator of the server, an admin of the instance, or an admin or a DJ of any station of the server, and returns a message.
/// </summary>
internal sealed class StationRoleOrAdministratorCheck(IDbActions dbActions) : IContextCheck<StationRoleOrAdministratorCheckAttribute>
{
    private static readonly AzuraCastDiscordPermission[] AnyRoleOfAStation = [AzuraCastDiscordPermission.StationDJGroup];
    private readonly IDbActions _dbActions = dbActions;

    public ValueTask<string?> ExecuteCheckAsync(StationRoleOrAdministratorCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return ExecuteCheckCoreAsync(context, context.Guild, context.Member);
    }

    private async ValueTask<string?> ExecuteCheckCoreAsync(CommandContext context, DiscordGuild guild, DiscordMember member)
    {
        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        return await FindRefusalAsync(guild.Id, member.Permissions, member.Roles.Select(static r => r.Id).ToHashSet());
    }

    /// <summary>
    /// Returns <see langword="null"/> when a member with these permissions and roles passes, and otherwise why not.
    /// </summary>
    /// <param name="guildId">The server of the command, which may have no AzuraCast instance.</param>
    /// <param name="permissions">The permissions of the member on the server.</param>
    /// <param name="memberRoleIds">The roles of the member.</param>
    public Task<string?> FindRefusalAsync(ulong guildId, DiscordPermissions permissions, IReadOnlySet<ulong> memberRoleIds)
    {
        ArgumentNullException.ThrowIfNull(memberRoleIds);

        return FindRefusalCoreAsync(guildId, permissions, memberRoleIds);
    }

    private async Task<string?> FindRefusalCoreAsync(ulong guildId, DiscordPermissions permissions, IReadOnlySet<ulong> memberRoleIds)
    {
        if (permissions.HasPermission(DiscordPermission.Administrator))
            return null;

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId, AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationPreferences);
        if (azuraCast is null)
            return GeneralTextConstants.AdministratorRequired;

        bool isAllowed = AzuraCastDiscordPermissionCheck.IsInstanceAdmin(azuraCast.Preferences, memberRoleIds)
            || azuraCast.Stations.Any(s => AzuraCastDiscordPermissionCheck.IsAllowed(AnyRoleOfAStation, azuraCast.Preferences, s, memberRoleIds));

        return (isAllowed) ? null : GeneralTextConstants.StationRoleOrAdministratorRequired;
    }
}
