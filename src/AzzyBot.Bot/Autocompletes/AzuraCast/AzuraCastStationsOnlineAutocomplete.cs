using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

public sealed class AzuraCastStationsOnlineAutocomplete(ILogger<AzuraCastStationsOnlineAutocomplete> logger, IAzuraCastApiService azuraCastApi, IDbActions dbActions) : IAutoCompleteProvider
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
        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id, loadStations: true);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            return [];
        }

        if (!azuraCast.IsOnline)
            return [];

        Uri baseUrl = new(Crypto.Decrypt(azuraCast.BaseUrl));
        string apiKey = Crypto.Decrypt(azuraCast.AdminApiKey);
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
