using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.AzuraCast;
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

internal sealed class AzuraCastOnlineCheck(ILogger<AzuraCastOnlineCheck> logger, IDbActions dbActions, IAzuraCastPingService pingService) : IContextCheck<AzuraCastOnlineCheckAttribute>
{
    private readonly ILogger<AzuraCastOnlineCheck> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IAzuraCastPingService _pingService = pingService;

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

        return await CheckInstanceAsync(guild.Id);
    }

    public async Task<string?> CheckInstanceAsync(ulong guildId)
    {
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId, AzuraCastIncludes.Checks | AzuraCastIncludes.Preferences | AzuraCastIncludes.Guild);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guildId);
            return "AzuraCast is null!";
        }

        return (azuraCast.IsOnline || await IsBackAsync(azuraCast)) ? null : "Offline";
    }

    /// <summary>
    /// Asks an offline instance whether it is back, unless the status check does that already.
    /// </summary>
    private async Task<bool> IsBackAsync(AzuraCastEntity azuraCast)
    {
        return !azuraCast.Checks.ServerStatus
            && azuraCast.Checks.ServerStatusOnCommand
            && await _pingService.PingInstanceAsync(azuraCast, announcesOutage: false);
    }
}
