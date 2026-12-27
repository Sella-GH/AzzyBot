using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net.Http;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

public sealed class AzuraCastStationLogAutocomplete(ILogger<AzuraCastStationLogAutocomplete> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService) : IAutoCompleteProvider
{
    private readonly ILogger<AzuraCastStationLogAutocomplete> _logger = logger;
    private readonly IAzuraCastApiService _azuraCastApi = azuraCastApi;
    private readonly ICronJobManager _cronJobManager = cronJobManager;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;

    public ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteAsync(AutoCompleteContext context)
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return AutoCompleteCoreAsync(context, context.Guild);
    }

    private async ValueTask<IEnumerable<DiscordAutoCompleteChoice>> AutoCompleteCoreAsync(AutoCompleteContext context, DiscordGuild guild)
    {
        int stationId = Convert.ToInt32(context.Options.Single(static o => string.Equals(o.Name, "station", StringComparison.Ordinal) && o.Value is not null).Value, CultureInfo.InvariantCulture);
        if (stationId is 0)
            return [];

        AzuraCastStationEntity? station = await _dbActions.ReadAzuraCastStationAsync(guild.Id, stationId, loadAzuraCast: true, loadAzuraCastPreferences: true);
        if (station is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guild.Id, 0, stationId);
            return [];
        }

        if (!station.AzuraCast.IsOnline)
            return [];

        Uri baseUrl = new(Crypto.Decrypt(station.AzuraCast.BaseUrl));
        string apiKey = (string.IsNullOrEmpty(station.ApiKey))
            ? Crypto.Decrypt(station.AzuraCast.AdminApiKey)
            : Crypto.Decrypt(station.ApiKey);

        IEnumerable<AzuraSystemLogEntry>? stationLogs;
        try
        {
            stationLogs = await _azuraCastApi.GetStationLogsAsync(baseUrl, apiKey, stationId);
            if (stationLogs is null)
            {
                await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **station logs** endpoint.\n{_azuraCastApi.AzuraCastPermissionsWiki}");
                return [];
            }
        }
        catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException)
        {
            _cronJobManager.RunAzuraStatusPingJob(station.AzuraCast);
            return [];
        }

        string? search = context.UserInput;
        List<DiscordAutoCompleteChoice> results = [with(25)];
        foreach (AzuraSystemLogEntry log in stationLogs)
        {
            if (results.Count is 25)
                break;

            if (!string.IsNullOrWhiteSpace(search) && !log.Name.Contains(search, StringComparison.OrdinalIgnoreCase))
                continue;

            results.Add(new(log.Name, log.Key));
        }

        return results;
    }
}
