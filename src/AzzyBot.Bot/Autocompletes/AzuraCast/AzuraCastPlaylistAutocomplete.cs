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
using AzzyBot.Core.Constants;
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

public sealed class AzuraCastPlaylistAutocomplete(ILogger<AzuraCastPlaylistAutocomplete> logger, IAzuraCastApiService azuraCastApi, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService) : IAutoCompleteProvider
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
        int stationId = Convert.ToInt32(context.Options.Single(static o => string.Equals(o.Name, "station", StringComparison.Ordinal) && o.Value is not null).Value, CultureInfo.InvariantCulture);
        if (stationId is 0)
            return [];

        AzuraCastStationEntity? station;
        try
        {
            station = await _dbActions.ReadAzuraCastStationAsync(guild.Id, stationId, loadAzuraCast: true, loadAzuraCastPreferences: true);
            if (station is null)
            {
                _logger.DatabaseAzuraCastStationNotFound(guild.Id, 0, stationId);
                return [];
            }
        }
        catch (InvalidOperationException)
        {
            return [];
        }

        bool needState = string.Equals(context.Command.Name, "switch-playlist", StringComparison.Ordinal);
        string? search = context.UserInput;
        string apiKey = (!string.IsNullOrEmpty(station.ApiKey))
            ? Crypto.Decrypt(station.ApiKey)
            : Crypto.Decrypt(station.AzuraCast.AdminApiKey);

        Uri baseUrl = new(Crypto.Decrypt(station.AzuraCast.BaseUrl));
        IEnumerable<AzuraPlaylist>? playlists;
        try
        {
            playlists = await _azuraCast.GetPlaylistsAsync(baseUrl, apiKey, stationId);
            if (playlists is null)
            {
                await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station ({stationId}).\n{_azuraCast.AzuraCastPermissionsWiki}"));
                return [];
            }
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
                results.Add(new($"{playlist.Name} ({FormattingSharedUtils.GetReadableBool(playlist.IsEnabled, ReadableBools.EnabledDisabled, lower: true)})", playlist.Id));
            }
            else
            {
                results.Add(new(playlist.Name, playlist.Id));
            }
        }

        return results;
    }
}
