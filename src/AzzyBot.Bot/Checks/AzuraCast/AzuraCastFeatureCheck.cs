using System;
using System.Globalization;
using System.Threading.Tasks;

using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Bot.Extensions.AzuraCast;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Checks.AzuraCast;

internal sealed class AzuraCastFeatureCheck(ILogger<AzuraCastFeatureCheck> logger, IDbActions dbActions) : IContextCheck<AzuraCastFeatureCheckAttribute>
{
    private readonly ILogger<AzuraCastFeatureCheck> _logger = logger;
    private readonly IDbActions _dbActions = dbActions;

    public ValueTask<string?> ExecuteCheckAsync(AzuraCastFeatureCheckAttribute attribute, CommandContext context)
    {
        ArgumentNullException.ThrowIfNull(attribute);
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return ExecuteCheckCoreAsync(attribute, context, context.Guild);
    }

    private async ValueTask<string?> ExecuteCheckCoreAsync(AzuraCastFeatureCheckAttribute attribute, CommandContext context, DiscordGuild guild)
    {
        if (context is SlashCommandContext slashContext && slashContext.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        // A command with this check always names a station, and none has the number 0.
        int stationId = context.ReadStationOption() ?? 0;

        switch (attribute.Feature)
        {
            case AzuraCastFeatures.FileUploading:
                AzuraCastStationPreferencesEntity? azuraCastStation = await _dbActions.ReadAzuraCastStationPreferencesAsync(guild.Id, stationId);
                if (azuraCastStation is null)
                {
                    _logger.DatabaseAzuraCastStationPreferencesNotFound(guild.Id, 0, stationId);
                    return "AzuraCast station is null!";
                }

                if (azuraCastStation.FileUploadChannelId is not 0)
                    return null;

                return azuraCastStation.StationAdminRoleId.ToString(CultureInfo.InvariantCulture);

            default:
                return "Feature not found!";
        }
    }
}
