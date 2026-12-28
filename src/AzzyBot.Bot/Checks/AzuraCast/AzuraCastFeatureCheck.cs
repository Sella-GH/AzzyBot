using System;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Checks.AzuraCast;

public sealed class AzuraCastFeatureCheck(ILogger<AzuraCastFeatureCheck> logger, IDbActions dbActions) : IContextCheck<AzuraCastFeatureCheckAttribute>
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
        SlashCommandContext? slashContext = context as SlashCommandContext;
        if (slashContext?.Interaction.ResponseState is DiscordInteractionResponseState.Unacknowledged)
            await context.DeferResponseAsync();

        int stationId = 0;
        if (slashContext is not null)
            stationId = Convert.ToInt32(slashContext.Interaction.Data.Options.Single(static o => string.Equals(o.Name, "upload-files", StringComparison.Ordinal)).Options.Single(static o => string.Equals(o.Name, "station", StringComparison.Ordinal)).Value, CultureInfo.InvariantCulture);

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
