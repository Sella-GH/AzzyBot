using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Core.Constants;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Autocompletes.AzuraCast;

public sealed class AzuraCastRequestAutocomplete(ILogger<AzuraCastRequestAutocomplete> logger, IAzuraCastApiService azuraCast, IDbActions dbActions, IDiscordBotService botService) : IAutoCompleteProvider
{
    private readonly ILogger<AzuraCastRequestAutocomplete> _logger = logger;
    private readonly IAzuraCastApiService _azuraCast = azuraCast;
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
        int stationId = AzuraCastAutocompleteLookup.ReadStationOption(context);
        if (stationId is 0)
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

        string? search = context.UserInput;
        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(station.AzuraCast, station);
        List<DiscordAutoCompleteChoice> results = [with(25)];

        if (station.AzuraCast.IsOnline && string.Equals(context.Command.Name, "delete-song-request", StringComparison.Ordinal))
        {
            IEnumerable<AzuraRequestQueueItem>? requests = await _azuraCast.GetStationRequestItemsAsync(baseUrl, apiKey, stationId, history: false);
            if (requests is null)
            {
                await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **requests** endpoint on station ({stationId}).\n{_azuraCast.AzuraCastPermissionsWiki}"));
                return results;
            }

            AddResultsFromSongs(results, requests, search);

            return results;
        }

        if (station.AzuraCast.IsOnline)
        {
            AzuraAdminStationConfig? config = await _azuraCast.GetStationAdminConfigAsync(baseUrl, apiKey, stationId);
            if (config is null)
            {
                await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, $"I don't have the permission to access the **administrative station** endpoint.\n{_azuraCast.AzuraCastPermissionsWiki}");
                return results;
            }

            if (config.EnableRequests)
            {
                IEnumerable<AzuraRequest>? requests = await _azuraCast.GetRequestableSongsAsync(baseUrl, apiKey, stationId);
                if (requests is null)
                {
                    await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **requests** endpoint on station ({stationId}).\n{_azuraCast.AzuraCastPermissionsWiki}"));
                    return results;
                }

                AddResultsFromSongs(results, requests, search);
            }
            else
            {
                IEnumerable<AzuraFileDetails>? filesOnline = await _azuraCast.GetFilesOnlineDetailedAsync(baseUrl, apiKey, stationId);
                if (filesOnline is null)
                {
                    await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **files** endpoint on station ({stationId}).\n{_azuraCast.AzuraCastPermissionsWiki}"));
                    return results;
                }

                IEnumerable<AzuraPlaylist>? playlists = await _azuraCast.GetPlaylistsWithRequestsAsync(baseUrl, apiKey, stationId);
                if (playlists is null)
                {
                    await _botService.SendMessageAsync(station.AzuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station ({stationId}).\n{_azuraCast.AzuraCastPermissionsWiki}"));
                    return results;
                }

                // Get all files that are in the playlists that have requests enabled.
                IEnumerable<AzuraFile> fileRequests = filesOnline.Where(f => f.Playlists.Any(p => playlists.Any(playlist => playlist.Id == p.Id)));
                AddResultsFromSongs(results, fileRequests, search);
            }

            return results;
        }

        // The cached files have no request id, which is what delete-song-request asks for.
        if (!station.Checks.FileChanges || string.Equals(context.Command.Name, "delete-song-request", StringComparison.Ordinal))
            return results;

        IEnumerable<AzuraFile> filesLocal = await _azuraCast.GetFilesLocalAsync(station.AzuraCast.GuildId, station.AzuraCast.Id, station.Id, station.StationId);
        AddResultsFromSongs(results, filesLocal, search);

        return results;
    }

    private static void AddResultsFromSongs<T>(List<DiscordAutoCompleteChoice> results, IEnumerable<T> songs, string? search)
    {
        StringBuilder songResult = new();
        foreach (T song in songs)
        {
            if (results.Count is 25)
                break;

            if (song is null)
                continue;

            string title;
            string artist;
            string uniqueId = string.Empty;
            int requestId = 0;
            switch (song)
            {
                case AzuraRequest request:
                    title = request.Song.Title ?? string.Empty;
                    artist = request.Song.Artist ?? string.Empty;
                    uniqueId = request.Song.SongId ?? string.Empty;
                    break;

                case AzuraFile file:
                    title = file.Title ?? string.Empty;
                    artist = file.Artist ?? string.Empty;
                    uniqueId = file.SongId ?? string.Empty;
                    break;

                case AzuraRequestQueueItem requestQueueItem:
                    title = requestQueueItem.Track.Title ?? string.Empty;
                    artist = requestQueueItem.Track.Artist ?? string.Empty;
                    requestId = requestQueueItem.Id;
                    break;

                default:
                    continue;
            }

            if (!string.IsNullOrWhiteSpace(search) && (!title.Contains(search, StringComparison.OrdinalIgnoreCase) && !artist.Contains(search, StringComparison.OrdinalIgnoreCase)))
                continue;

            songResult.Append(title);
            if (!string.IsNullOrEmpty(artist))
                songResult.Append(CultureConstants.UserText, $" - {artist}");

            string choiceValue = (string.IsNullOrEmpty(uniqueId))
                ? requestId.ToString(CultureInfo.InvariantCulture)
                : uniqueId;

            results.Add(new(songResult.ToString(), choiceValue));
            songResult.Clear();
        }
    }
}
