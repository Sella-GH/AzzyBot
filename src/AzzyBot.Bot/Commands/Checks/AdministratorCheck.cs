using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Helpers;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

namespace AzzyBot.Bot.Commands.Checks;

/// <summary>
/// Represents a context check that refuses a user without the Discord permission Administrator on the server.
/// </summary>
/// <remarks>
/// RequirePermissions only sets who sees a slash command at first and does not look at the user when the command runs.
/// </remarks>
public sealed class AdministratorCheck : IContextCheck<AdministratorCheckAttribute>
{
    public async ValueTask<string?> ExecuteCheckAsync(AdministratorCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Member);

        if (context is SlashCommandContext ctx && ctx.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        // The permissions on the server, which are all of them for its owner
        return FindRefusal(context.Member.Permissions);
    }

    /// <summary>
    /// Returns <see langword="null"/> when a member with these permissions passes, and otherwise why not.
    /// </summary>
    public static string? FindRefusal(DiscordPermissions permissions)
        => (permissions.HasPermission(DiscordPermission.Administrator)) ? null : GeneralStrings.AdministratorRequired;
}
