using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Checks.General;

public sealed class ModuleActivatedCheck(ILogger<ModuleActivatedCheck> logger, IDbActions dbActions) : IContextCheck<ModuleActivatedCheckAttribute>
{
    private readonly ILogger<ModuleActivatedCheck> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;

    public async ValueTask<string?> ExecuteCheckAsync(ModuleActivatedCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(attribute);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild);

        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        foreach (AzzyModules module in attribute.Modules)
        {
            switch (module)
            {
                case AzzyModules.AzuraCast:
                    AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(context.Guild.Id);
                    if (azuraCast is null)
                    {
                        _logger.DatabaseAzuraCastNotFound(context.Guild.Id);
                        return ModuleCheckTextConstants.AzuraCastIsNull;
                    }

                    return null;

                case AzzyModules.LegalTerms:
                    GuildEntity? guild = await _dbActions.ReadGuildAsync(context.Guild.Id);
                    if (guild is null)
                    {
                        _logger.DatabaseGuildNotFound(context.Guild.Id);
                        return ModuleCheckTextConstants.GuildIsNull;
                    }

                    if (!guild.LegalsAccepted)
                        return ModuleCheckTextConstants.LegalsNotAccepted;

                    return null;

                default:
                    return ModuleCheckTextConstants.ModuleNotFound;
            }
        }

        return null;
    }
}
