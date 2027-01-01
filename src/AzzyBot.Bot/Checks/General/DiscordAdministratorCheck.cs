using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

namespace AzzyBot.Bot.Checks.General;

/// <summary>
/// Fails a command whose user lacks the Discord permission Administrator on the server, and returns a message.
/// </summary>
internal sealed class DiscordAdministratorCheck : IContextCheck<DiscordAdministratorCheckAttribute>
{
    public ValueTask<string?> ExecuteCheckAsync(DiscordAdministratorCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(attribute);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return ExecuteCheckCoreAsync(attribute, context, context.Member);
    }

    /// <summary>
    /// Returns <see langword="null"/> when a member with these permissions passes, and otherwise why not.
    /// </summary>
    public static string? FindRefusal(DiscordPermissions permissions)
    {
        return (permissions.HasPermission(DiscordPermission.Administrator))
            ? null
            : GeneralTextConstants.AdministratorRequired;
    }

    private static async ValueTask<string?> ExecuteCheckCoreAsync(DiscordAdministratorCheckAttribute attribute, CommandContext context, DiscordMember member)
    {
        if (attribute.DefersAnswer && context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        // The permissions on the server, which are all of them for its owner.
        return FindRefusal(member.Permissions);
    }
}
