using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

internal sealed class AzuraCastStationsInDbAutocomplete(ILogger<AzuraCastStationsInDbAutocomplete> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService) : IAutoCompleteProvider
{
    private readonly ILogger<AzuraCastStationsInDbAutocomplete> _logger = logger;
    private readonly IAzuraCastApiService _azuraCast = azuraCastApi;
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
        AzuraCastEntity? azuraCast = await AzuraCastAutocompleteLookup.ReadInstanceAsync(_dbActions, _logger, guild.Id, AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationPreferences | AzuraCastIncludes.Guild);
        if (azuraCast is null)
            return [];

        if (!azuraCast.IsOnline)
            return [];

        // Before every request to AzuraCast, which only a member who may run the command causes.
        IReadOnlyList<AzuraCastStationEntity> stationsInDb = AzuraCastAutocompleteLookup.FindAllowedStations(context, azuraCast);
        if (stationsInDb.Count is 0)
            return [];

        string? search = context.UserInput;
        Uri baseUrl = new(Crypto.Decrypt(azuraCast.BaseUrl));
        string adminApiKey = Crypto.Decrypt(azuraCast.AdminApiKey);
        List<DiscordAutoCompleteChoice> results = [with(25)];
        foreach (AzuraCastStationEntity station in stationsInDb)
        {
            if (results.Count is 25)
                break;

            string stationApiKey = (string.IsNullOrEmpty(station.ApiKey))
                ? adminApiKey
                : Crypto.Decrypt(station.ApiKey);

            AzuraStation? azuraStation;
            try
            {
                azuraStation = await _azuraCast.GetStationAsync(baseUrl, stationApiKey, station.StationId);
                if (azuraStation is null)
                {
                    await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** (ID: {station.StationId}) endpoint.\n{_azuraCast.AzuraCastPermissionsGuide}"));
                    return results;
                }
            }
            catch (AzuraCastRequestException exception)
            {
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, exception.DescribeForUser());
                return results;
            }
            catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException)
            {
                _cronJobManager.RunAzuraStatusPingJob(azuraCast);
                return results;
            }

            if (!string.IsNullOrWhiteSpace(search) && !azuraStation.Name.Contains(search, StringComparison.OrdinalIgnoreCase))
                continue;

            AzuraAdminStationConfig? config;
            try
            {
                config = await _azuraCast.GetStationAdminConfigAsync(baseUrl, adminApiKey, station.StationId);
            }
            catch (AzuraCastRequestException exception)
            {
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, exception.DescribeForUser());
                return results;
            }

            if (config is null)
            {
                await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **administrative station** endpoint.\n{_azuraCast.AzuraCastPermissionsGuide}");
                return results;
            }

            switch (context.Command.Name)
            {
                case "play-mount":
                    if (config.IsEnabled)
                        results.Add(AutocompleteChoices.Create(azuraStation.Name, station.StationId));

                    break;

                case "start-station" when config.IsEnabled:
                case "stop-station" when !config.IsEnabled:
                    continue;

                case "start-station" when !config.IsEnabled:
                case "stop-station" when config.IsEnabled:
                    results.Add(AutocompleteChoices.Create($"{azuraStation.Name} ({FormattingSharedUtils.GetReadableBool(config.IsEnabled, ReadableBools.StartedStopped, LetterCase.Lower)})", station.StationId));
                    break;

                case "toggle-song-requests":
                    results.Add(AutocompleteChoices.Create($"{azuraStation.Name} ({FormattingSharedUtils.GetReadableBool(config.EnableRequests, ReadableBools.EnabledDisabled, LetterCase.Lower)})", station.StationId));
                    break;

                default:
                    results.Add(AutocompleteChoices.Create(azuraStation.Name, station.StationId));
                    break;
            }
        }

        return results;
    }
}
