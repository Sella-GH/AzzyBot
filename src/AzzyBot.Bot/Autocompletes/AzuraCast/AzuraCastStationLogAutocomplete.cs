using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

internal sealed class AzuraCastStationLogAutocomplete(ILogger<AzuraCastStationLogAutocomplete> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService) : IAutoCompleteProvider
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
        int stationId = AzuraCastAutocompleteLookup.ReadStationOption(context) ?? 0;
        if (stationId is 0)
            return [];

        if (!await AzuraCastAutocompleteLookup.IsAllowedAsync(context, stationId))
            return [];

        AzuraCastStationEntity? station = await AzuraCastAutocompleteLookup.ReadStationAsync(_dbActions, _logger, guild.Id, stationId);
        if (station is null)
            return [];

        if (!station.AzuraCast.IsOnline)
            return [];

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(station.AzuraCast, station);

        IEnumerable<AzuraSystemLogEntry>? stationLogs;
        try
        {
            stationLogs = await _azuraCastApi.GetStationLogsAsync(baseUrl, apiKey, stationId);
            if (stationLogs is null)
            {
                await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **station logs** endpoint.\n{_azuraCastApi.AzuraCastPermissionsGuide}");
                return [];
            }
        }
        catch (AzuraCastRequestException exception)
        {
            await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, exception.DescribeForUser());
            return [];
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

            results.Add(AutocompleteChoices.Create(log.Name, log.Key));
        }

        return results;
    }
}
