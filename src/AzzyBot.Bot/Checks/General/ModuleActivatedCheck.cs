using System;
using System.Collections.Generic;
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

internal sealed class ModuleActivatedCheck(ILogger<ModuleActivatedCheck> logger, IDbActions dbActions) : IContextCheck<ModuleActivatedCheckAttribute>
{
    private readonly ILogger<ModuleActivatedCheck> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;

    public ValueTask<string?> ExecuteCheckAsync(ModuleActivatedCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(attribute);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ExecuteCheckCoreAsync(attribute, context, context.Guild);
    }

    private async ValueTask<string?> ExecuteCheckCoreAsync(ModuleActivatedCheckAttribute attribute, CommandContext context, DiscordGuild discordGuild)
    {
        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        return await CheckModulesAsync(attribute.Modules, discordGuild.Id);
    }

    /// <summary>
    /// Checks every module in its order and returns why the first one that is not ready fails, or <see langword="null"/>.
    /// </summary>
    public Task<string?> CheckModulesAsync(IReadOnlyList<AzzyModules> modules, ulong guildId)
    {
        ArgumentNullException.ThrowIfNull(modules);

        return CheckModulesCoreAsync(modules, guildId);
    }

    private async Task<string?> CheckModulesCoreAsync(IReadOnlyList<AzzyModules> modules, ulong guildId)
    {
        foreach (AzzyModules module in modules)
        {
            string? failure = module switch
            {
                AzzyModules.AzuraCast => await CheckAzuraCastAsync(guildId),
                AzzyModules.LegalTerms => await CheckLegalTermsAsync(guildId),
                _ => ModuleCheckTextConstants.ModuleNotFound
            };

            if (failure is not null)
                return failure;
        }

        return null;
    }

    private async Task<string?> CheckAzuraCastAsync(ulong guildId)
    {
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId);
        if (azuraCast is not null)
            return null;

        _logger.DatabaseAzuraCastNotFound(guildId);

        return ModuleCheckTextConstants.AzuraCastIsNull;
    }

    private async Task<string?> CheckLegalTermsAsync(ulong guildId)
    {
        GuildEntity? guild = await _dbActions.ReadGuildAsync(guildId);
        if (guild is null)
        {
            _logger.DatabaseGuildNotFound(guildId);
            return ModuleCheckTextConstants.GuildIsNull;
        }

        return (guild.LegalsAccepted) ? null : ModuleCheckTextConstants.LegalsNotAccepted;
    }
}
