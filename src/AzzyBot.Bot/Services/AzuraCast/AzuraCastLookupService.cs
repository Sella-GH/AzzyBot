using System;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Services.AzuraCast;

public sealed class AzuraCastLookupService(IDbActions dbActions) : IAzuraCastLookupService
{
    private readonly IDbActions _dbActions = dbActions;

    public Task<AzuraCastEntity?> ReadInstanceAsync(CommandContext context, ILogger logger, ulong guildId, bool loadChecks = false, bool loadPreferences = false, bool loadStations = false, bool loadStationChecks = false, bool loadStationPreferences = false, bool loadGuild = false)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(logger);

        return ReadInstanceCoreAsync(context, logger, guildId, loadChecks, loadPreferences, loadStations, loadStationChecks, loadStationPreferences, loadGuild);
    }

    public Task<AzuraCastStationEntity?> FindStationAsync(CommandContext context, ILogger logger, ulong guildId, AzuraCastEntity azuraCast, int stationId)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(logger);
        ArgumentNullException.ThrowIfNull(azuraCast);

        return FindStationCoreAsync(context, logger, guildId, azuraCast, stationId);
    }

    private async Task<AzuraCastEntity?> ReadInstanceCoreAsync(CommandContext context, ILogger logger, ulong guildId, bool loadChecks, bool loadPreferences, bool loadStations, bool loadStationChecks, bool loadStationPreferences, bool loadGuild)
    {
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guildId, loadChecks, loadPreferences, loadStations, loadStationChecks, loadStationPreferences, loadGuild);
        if (azuraCast is null)
        {
            logger.DatabaseAzuraCastNotFound(guildId);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
        }

        return azuraCast;
    }

    private static async Task<AzuraCastStationEntity?> FindStationCoreAsync(CommandContext context, ILogger logger, ulong guildId, AzuraCastEntity azuraCast, int stationId)
    {
        AzuraCastStationEntity? station = azuraCast.Stations.FirstOrDefault(s => s.StationId == stationId);
        if (station is null)
        {
            logger.DatabaseAzuraCastStationNotFound(guildId, azuraCast.Id, stationId);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
        }

        return station;
    }
}
