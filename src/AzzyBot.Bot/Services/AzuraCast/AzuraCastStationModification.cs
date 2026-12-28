using System;
using System.Threading.Tasks;

using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

namespace AzzyBot.Bot.Services.AzuraCast;

/// <summary>
/// Stores the changes of one station in the order that leaves it as it was when its new number is refused.
/// </summary>
public static class AzuraCastStationModification
{
    /// <summary>
    /// Stores the number and the key first, then the preferences, and returns whether the station took the change.
    /// </summary>
    /// <param name="dbActions">The database.</param>
    /// <param name="guildId">The server of the station.</param>
    /// <param name="station">The number that the station has.</param>
    /// <param name="update">The new number and key, both of which may be missing.</param>
    /// <param name="storePreferencesAsync">Stores the preferences of the station with the number that it gets.</param>
    public static Task<bool> StoreAsync(IDbActions dbActions, ulong guildId, int station, AzuraCastStationUpdate update, Func<int, Task> storePreferencesAsync)
    {
        ArgumentNullException.ThrowIfNull(dbActions);
        ArgumentNullException.ThrowIfNull(update);
        ArgumentNullException.ThrowIfNull(storePreferencesAsync);

        return StoreCoreAsync(dbActions, guildId, station, update, storePreferencesAsync);
    }

    private static async Task<bool> StoreCoreAsync(IDbActions dbActions, ulong guildId, int station, AzuraCastStationUpdate update, Func<int, Task> storePreferencesAsync)
    {
        bool changesStation = update.NewStationId is not null || !string.IsNullOrWhiteSpace(update.ApiKey);
        if (changesStation && !await dbActions.UpdateAzuraCastStationAsync(guildId, station, update))
            return false;

        await storePreferencesAsync(update.NewStationId ?? station);

        return true;
    }
}
