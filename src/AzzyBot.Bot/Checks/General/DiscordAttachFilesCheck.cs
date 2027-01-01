using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Services.Discord;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

namespace AzzyBot.Bot.Checks.General;

/// <summary>
/// Fails a command whose user lacks the Discord permission Attach Files in the channel of the command, and returns a message.
/// </summary>
internal sealed class DiscordAttachFilesCheck(IDiscordBotService botService) : IContextCheck<DiscordAttachFilesCheckAttribute>
{
    private readonly IDiscordBotService _botService = botService;

    public ValueTask<string?> ExecuteCheckAsync(DiscordAttachFilesCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Member, nameof(context));

        return ExecuteCheckCoreAsync(context, context.Member);
    }

    private async ValueTask<string?> ExecuteCheckCoreAsync(CommandContext context, DiscordMember member)
    {
        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        return (await _botService.CheckChannelPermissionsAsync(member, context.Channel.Id, [DiscordPermission.AttachFiles]))
            ? null
            : GeneralTextConstants.AttachFilesRequired;
    }
}
