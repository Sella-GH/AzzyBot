using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.AzuraCast;
using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Choices.General;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Bot.Enums.General;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Enums.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands;
using DSharpPlus.Commands.ContextChecks;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.ArgumentModifiers;
using DSharpPlus.Entities;

using Microsoft.Extensions.Logging;

namespace AzzyBot.Bot.Commands.AzuraCast;

[Command("dj")]
[RequireGuild]
[ModuleActivatedCheck([AzzyModules.LegalTerms, AzzyModules.AzuraCast])]
[AzuraCastOnlineCheck]
public sealed class DjGroup(ILogger<DjGroup> logger, IAzuraCastApiService azuraCastApi, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider)
{
    private readonly ILogger<DjGroup> _logger = logger;
    private readonly IAzuraCastApiService _azuraCastApi = azuraCastApi;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    [Command("add-internal-song-request")]
    [Description("Adds an internal song request which will be played ASAP. This bypasses the usual api.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationDJGroup, AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask AddInternalSongRequestAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to add the song request.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The song you want to request.")][SlashAutoCompleteProvider<AzuraCastRequestAutocomplete>] string song
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return AddInternalSongRequestCoreAsync(context, context.Guild, station, song);
    }

    private async ValueTask AddInternalSongRequestCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, string song)
    {
        _logger.CommandRequested(nameof(AddInternalSongRequestAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id, loadStations: true);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? azuraCastStation = azuraCast.Stations.FirstOrDefault(s => s.StationId == station);
        if (azuraCastStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guild.Id, azuraCast.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        string apiKey = (!string.IsNullOrEmpty(azuraCastStation.ApiKey))
            ? Crypto.Decrypt(azuraCastStation.ApiKey)
            : Crypto.Decrypt(azuraCast.AdminApiKey);

        Uri baseUrl = new(Crypto.Decrypt(azuraCast.BaseUrl));

        AzuraAdminStationConfig? stationConfig = await _azuraCastApi.GetStationAdminConfigAsync(baseUrl, apiKey, station);
        if (stationConfig is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **administrative station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return;
        }

        if (!stationConfig.IsEnabled)
        {
            await context.EditResponseAsync(GeneralTextConstants.StationOffline);
            return;
        }

        IEnumerable<AzuraFile>? songs = await _azuraCastApi.GetFilesOnlineBasicAsync(baseUrl, apiKey, station);
        if (songs is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **files** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return;
        }

        AzuraFile? songData = songs.FirstOrDefault(s => string.Equals(s.SongId, song, StringComparison.OrdinalIgnoreCase));
        if (songData is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.SongRequestNotFound);
            return;
        }

        await _azuraCastApi.RequestInternalSongAsync(baseUrl, apiKey, station, songData.Path);
        await _dbActions.CreateAzuraCastStationRequestAsync(guild.Id, station, songData.SongId, isInternal: true);

        AzuraRequest? request = await _azuraCastApi.GetRequestableSongAsync(baseUrl, apiKey, station, songData.SongId);
        if (request is not null)
        {
            DiscordEmbed embed = EmbedBuilder.BuildAzuraCastMusicSearchSongEmbed(request, isQueued: false, isPlayed: false);
            await context.EditResponseAsync("You're sneaky! But I slid in the song quietly.", embed);
            return;
        }

        await context.EditResponseAsync($"You're sneaky! I slid in the song **{songData.Title}** by **{songData.Artist}**.");
    }

    [Command("delete-song-request")]
    [Description("Delete a song request from the selected station.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationDJGroup, AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask DeleteSongRequestAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to delete the song request.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The request id of the song you want to delete.")][SlashAutoCompleteProvider<AzuraCastRequestAutocomplete>] int requestId = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return DeleteSongRequestCoreAsync(context, context.Guild, station, requestId);
    }

    private async ValueTask DeleteSongRequestCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, int requestId)
    {
        _logger.CommandRequested(nameof(DeleteSongRequestAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id, loadStations: true);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? azuraCastStation = azuraCast.Stations.FirstOrDefault(s => s.StationId == station);
        if (azuraCastStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guild.Id, azuraCast.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        string apiKey = (!string.IsNullOrEmpty(azuraCastStation.ApiKey))
            ? Crypto.Decrypt(azuraCastStation.ApiKey)
            : Crypto.Decrypt(azuraCast.AdminApiKey);

        Uri baseUrl = new(Crypto.Decrypt(azuraCast.BaseUrl));

        await _azuraCastApi.DeleteStationSongRequestAsync(baseUrl, apiKey, station, requestId);

        if (requestId is 0)
        {
            await context.EditResponseAsync("I deleted all song requests.");
            return;
        }

        await context.EditResponseAsync(string.Create(CultureConstants.UserText, $"I deleted the song request with the id **{requestId}**."));
    }

    [Command("skip-song")]
    [Description("Skips the current song of the selected station.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationDJGroup, AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask SkipSongAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to skip the song.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return SkipSongCoreAsync(context, context.Guild, station);
    }

    private async ValueTask SkipSongCoreAsync(SlashCommandContext context, DiscordGuild guild, int station)
    {
        _logger.CommandRequested(nameof(SkipSongAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id, loadStations: true);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? azuraCastStation = azuraCast.Stations.FirstOrDefault(s => s.StationId == station);
        if (azuraCastStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guild.Id, azuraCast.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        if (azuraCastStation.LastSkipTime.AddSeconds(30) > _timeProvider.GetUtcNow())
        {
            await context.EditResponseAsync(GeneralTextConstants.SkipToFast);
            return;
        }

        string apiKey = (!string.IsNullOrEmpty(azuraCastStation.ApiKey))
            ? Crypto.Decrypt(azuraCastStation.ApiKey)
            : Crypto.Decrypt(azuraCast.AdminApiKey);

        Uri baseUrl = new(Crypto.Decrypt(azuraCast.BaseUrl));

        AzuraNowPlayingData? nowPlaying;
        try
        {
            nowPlaying = await _azuraCastApi.GetNowPlayingAsync(baseUrl, apiKey, station)
                ?? throw new HttpRequestException("NowPlaying is null.");
        }
        catch (Exception exception) when (exception is HttpRequestException or InvalidOperationException)
        {
            await context.EditResponseAsync(GeneralTextConstants.StationOffline);
            return;
        }

        await _azuraCastApi.SkipSongAsync(baseUrl, apiKey, station);

        await _dbActions.UpdateAzuraCastStationAsync(guild.Id, station, updateLastSkipTime: true);

        await context.EditResponseAsync($"I skipped **{nowPlaying.NowPlaying.Song.Title}** by **{nowPlaying.NowPlaying.Song.Artist}**.");
    }

    [Command("switch-playlist")]
    [Description("Switch the current playlist of the selected station.")]
    [AzuraCastDiscordPermissionCheck([AzuraCastDiscordPermission.StationDJGroup, AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup])]
    public ValueTask SwitchPlaylistAsync
    (
        SlashCommandContext context,
        [Description("The station of which you want to switch the playlist.")][SlashAutoCompleteProvider<AzuraCastStationsInDbAutocomplete>] int station,
        [Description("The playlist you want to switch to.")][SlashAutoCompleteProvider<AzuraCastPlaylistAutocomplete>] int playlistId,
        [Description("Choose if you want to disable all other active playlists from the station. Defaults to Yes.")][SlashChoiceProvider<BooleanYesNoStateProvider>] int removeOld = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return SwitchPlaylistCoreAsync(context, context.Guild, station, playlistId, removeOld);
    }

    private async ValueTask SwitchPlaylistCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, int playlistId, int removeOld)
    {
        _logger.CommandRequested(nameof(SwitchPlaylistAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _dbActions.ReadAzuraCastAsync(guild.Id, loadStations: true);
        if (azuraCast is null)
        {
            _logger.DatabaseAzuraCastNotFound(guild.Id);
            await context.EditResponseAsync(GeneralTextConstants.InstanceNotFound);
            return;
        }

        AzuraCastStationEntity? azuraCastStation = azuraCast.Stations.FirstOrDefault(s => s.StationId == station);
        if (azuraCastStation is null)
        {
            _logger.DatabaseAzuraCastStationNotFound(guild.Id, azuraCast.Id, station);
            await context.EditResponseAsync(GeneralTextConstants.StationNotFound);
            return;
        }

        string apiKey = (!string.IsNullOrEmpty(azuraCastStation.ApiKey))
            ? Crypto.Decrypt(azuraCastStation.ApiKey)
            : Crypto.Decrypt(azuraCast.AdminApiKey);

        Uri baseUrl = new(Crypto.Decrypt(azuraCast.BaseUrl));
        AzuraStation? azuraStation = await _azuraCastApi.GetStationAsync(baseUrl, apiKey, station);
        if (azuraStation is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return;
        }

        IReadOnlyList<AzuraPlaylistState>? states = await _azuraCastApi.SwitchPlaylistsAsync(baseUrl, apiKey, station, playlistId, removeOld is 1);
        if (states is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsWiki}"));
            return;
        }

        StringBuilder message = new();
        string playlistWord = (states.Count is 1) ? "playlist" : "playlists";
        message.AppendLine(CultureConstants.UserText, $"I switched the {playlistWord} for **{azuraStation.Name}**.");
        foreach (AzuraPlaylistState state in states)
        {
            message.AppendLine(CultureConstants.UserText, $"**{state.PlaylistName}** is now **{FormattingSharedUtils.GetReadableBool(state.PlaylistState, ReadableBools.EnabledDisabled, lower: true)}**.");
        }

        await context.EditResponseAsync(message.ToString());
    }
}
