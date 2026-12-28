using System;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

/// <summary>
/// Reads what an autocomplete needs of AzuraCast.
/// An autocomplete cannot answer with a message, so only the log says that something is not there.
/// </summary>
public static class AzuraCastAutocompleteLookup
{
    /// <summary>
    /// Reads the station that the user chose in the option before this one.
    /// </summary>
    public static int ReadStationOption(AutoCompleteContext context)
    {
        ArgumentNullException.ThrowIfNull(context);

        return Convert.ToInt32(context.Options.Single(static o => string.Equals(o.Name, "station", StringComparison.Ordinal) && o.Value is not null).Value, CultureInfo.InvariantCulture);
    }

    public static Task<AzuraCastEntity?> ReadInstanceAsync(IDbActions dbActions, ILogger logger, ulong guildId, AzuraCastIncludes includes = AzuraCastIncludes.None)
    {
        ArgumentNullException.ThrowIfNull(dbActions);
        ArgumentNullException.ThrowIfNull(logger);

        return ReadInstanceCoreAsync(dbActions, logger, guildId, includes);
    }

    /// <summary>
    /// Reads the station with its checks, its instance and the preferences of the instance.
    /// </summary>
    public static Task<AzuraCastStationEntity?> ReadStationAsync(IDbActions dbActions, ILogger logger, ulong guildId, int stationId)
    {
        ArgumentNullException.ThrowIfNull(dbActions);
        ArgumentNullException.ThrowIfNull(logger);

        return ReadStationCoreAsync(dbActions, logger, guildId, stationId);
    }

    private static async Task<AzuraCastEntity?> ReadInstanceCoreAsync(IDbActions dbActions, ILogger logger, ulong guildId, AzuraCastIncludes includes)
    {
        AzuraCastEntity? azuraCast = await dbActions.ReadAzuraCastAsync(guildId, includes);
        if (azuraCast is null)
            logger.DatabaseAzuraCastNotFound(guildId);

        return azuraCast;
    }

    private static async Task<AzuraCastStationEntity?> ReadStationCoreAsync(IDbActions dbActions, ILogger logger, ulong guildId, int stationId)
    {
        AzuraCastStationEntity? station = await dbActions.ReadAzuraCastStationAsync(guildId, stationId, AzuraCastStationIncludes.Checks | AzuraCastStationIncludes.Instance | AzuraCastStationIncludes.InstancePreferences);
        if (station is null)
            logger.DatabaseAzuraCastStationNotFound(guildId, 0, stationId);

        return station;
    }
}
