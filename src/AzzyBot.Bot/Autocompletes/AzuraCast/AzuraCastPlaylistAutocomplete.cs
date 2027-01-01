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
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

internal sealed class AzuraCastPlaylistAutocomplete(ILogger<AzuraCastPlaylistAutocomplete> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService) : IAutoCompleteProvider
{
    private readonly ILogger<AzuraCastPlaylistAutocomplete> _logger = logger;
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
        int stationId = AzuraCastAutocompleteLookup.ReadStationOption(context) ?? 0;
        if (stationId is 0)
            return [];

        if (!await AzuraCastAutocompleteLookup.IsAllowedAsync(context, stationId))
            return [];

        AzuraCastStationEntity? station;
        try
        {
            station = await AzuraCastAutocompleteLookup.ReadStationAsync(_dbActions, _logger, guild.Id, stationId);
            if (station is null)
                return [];
        }
        catch (InvalidOperationException)
        {
            return [];
        }

        bool needState = string.Equals(context.Command.Name, "switch-playlist", StringComparison.Ordinal);
        string? search = context.UserInput;
        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(station.AzuraCast, station);
        IEnumerable<AzuraPlaylist>? playlists;
        try
        {
            playlists = await _azuraCast.GetPlaylistsAsync(baseUrl, apiKey, stationId);
            if (playlists is null)
            {
                await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station ({stationId}).\n{_azuraCast.AzuraCastPermissionsGuide}"));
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

        List<DiscordAutoCompleteChoice> results = [with(25)];
        foreach (AzuraPlaylist playlist in playlists)
        {
            if (results.Count is 25)
                break;

            if (!string.IsNullOrWhiteSpace(search) && !playlist.Name.Contains(search, StringComparison.OrdinalIgnoreCase))
                continue;

            if (needState)
            {
                results.Add(AutocompleteChoices.Create($"{playlist.Name} ({FormattingSharedUtils.GetReadableBool(playlist.IsEnabled, ReadableBools.EnabledDisabled, LetterCase.Lower)})", playlist.Id));
            }
            else
            {
                results.Add(AutocompleteChoices.Create(playlist.Name, playlist.Id));
            }
        }

        return results;
    }
}
