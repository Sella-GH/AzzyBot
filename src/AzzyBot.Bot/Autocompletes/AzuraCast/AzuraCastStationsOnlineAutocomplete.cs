using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

internal sealed class AzuraCastStationsOnlineAutocomplete(ILogger<AzuraCastStationsOnlineAutocomplete> logger, IAzuraCastApiService azuraCastApi, IDbActions dbActions) : IAutoCompleteProvider
{
    private readonly ILogger<AzuraCastStationsOnlineAutocomplete> _logger = logger;
    private readonly IAzuraCastApiService _azuraCast = azuraCastApi;
    private readonly IDbActions _dbActions = dbActions;

    public ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteAsync(AutoCompleteContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return AutoCompleteCoreAsync(context, context.Guild);
    }

    private async ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteCoreAsync(AutoCompleteContext context, DiscordGuild guild)
    {
        // The station is what this option chooses, so the command names none yet.
        if (!await AzuraCastAutocompleteLookup.IsAllowedAsync(context, stationId: null))
            return [];

        AzuraCastEntity? azuraCast = await AzuraCastAutocompleteLookup.ReadInstanceAsync(_dbActions, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return [];

        if (!azuraCast.IsOnline)
            return [];

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForInstance(azuraCast);
        IEnumerable<AzuraCastStationEntity> stationsInDb = azuraCast.Stations;
        IEnumerable<AzuraAdminStationConfig>? stationsOnline = await _azuraCast.GetStationsAdminConfigAsync(baseUrl, apiKey);
        if (stationsOnline is null)
            return [];

        IEnumerable<AzuraAdminStationConfig> stations = stationsOnline.Where(o => !stationsInDb.Any(s => s.StationId == o.Id));
        string? search = context.UserInput;
        List<DiscordAutoCompleteChoice> results = [with(25)];
        foreach (AzuraAdminStationConfig station in stations)
        {
            if (results.Count is 25)
                break;

            if (!string.IsNullOrWhiteSpace(search) && !station.Name.Contains(search, StringComparison.OrdinalIgnoreCase))
                continue;

            results.Add(new DiscordAutoCompleteChoice($"{station.Name} ({FormattingSharedUtils.GetReadableBool(station.IsEnabled, ReadableBools.EnabledDisabled)})", station.Id));
        }

        return results;
    }
}
