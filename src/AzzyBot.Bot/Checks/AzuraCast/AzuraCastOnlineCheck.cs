using System;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Checks.AzuraCast;

internal sealed class AzuraCastOnlineCheck(ILogger<AzuraCastOnlineCheck> logger, IDbActions dbActions) : IContextCheck<AzuraCastOnlineCheckAttribute>
{
    private readonly ILogger<AzuraCastOnlineCheck> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;

    public ValueTask<string?> ExecuteCheckAsync(AzuraCastOnlineCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ExecuteCheckCoreAsync(context, context.Guild);
    }

    private async ValueTask<string?> ExecuteCheckCoreAsync(CommandContext context, DiscordGuild guild)
    {
        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            return "AzuraCast is null!";
        }

        return (azuraCast.IsOnline) ? null : "Offline";
    }
}
