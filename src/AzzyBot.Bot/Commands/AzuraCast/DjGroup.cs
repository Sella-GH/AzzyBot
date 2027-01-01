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
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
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
internal sealed class DjGroup(ILogger<DjGroup> logger, IAzuraCastApiService azuraCastApi, IDbActions dbActions, IDiscordBotService botService, IAzuraCastLookupService lookup)
{
    private readonly ILogger<DjGroup> _logger = logger;
    private readonly IAzuraCastApiService _azuraCastApi = azuraCastApi;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly IAzuraCastLookupService _lookup = lookup;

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

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

        AzuraAdminStationConfig? stationConfig = await _azuraCastApi.GetStationAdminConfigAsync(baseUrl, apiKey, station);
        if (stationConfig is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **administrative station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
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
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **files** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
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

        await AnswerWithRequestedSongAsync(context, baseUrl, apiKey, station, songData);
    }

    private async Task AnswerWithRequestedSongAsync(SlashCommandContext context, Uri baseUrl, string apiKey, int station, AzuraFile songData)
    {
        AzuraRequest? request = null;
        try
        {
            request = await _azuraCastApi.GetRequestableSongAsync(baseUrl, apiKey, station, songData.SongId);
        }
        catch (AzuraCastRequestException)
        {
            // AzuraCast already took the song, so the answer only leaves out the details.
        }

        if (request is not null)
        {
            SongRequestState songState = new() { IsQueued = false, IsPlayed = false };
            DiscordEmbed embed = AzuraCastStationEmbeds.BuildAzuraCastMusicSearchSongEmbed(request, songState);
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

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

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

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);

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

        // The pause stays when the skip fails, because an error does not say that AzuraCast did not skip.
        if (!await _dbActions.TryClaimAzuraCastStationSkipAsync(guild.Id, station, TimeSpan.FromSeconds(30)))
        {
            await context.EditResponseAsync(GeneralTextConstants.SkipToFast);
            return;
        }

        await _azuraCastApi.SkipSongAsync(baseUrl, apiKey, station);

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
        [Description("Choose if you want to disable all other active playlists from the station. Defaults to No.")][SlashChoiceProvider<BooleanYesNoStateProvider>] int removeOld = 0
    )
    {
        ArgumentNullException.ThrowIfNull(context);
        ArgumentNullException.ThrowIfNull(context.Guild, nameof(context));

        return SwitchPlaylistCoreAsync(context, context.Guild, station, playlistId, removeOld);
    }

    private async ValueTask SwitchPlaylistCoreAsync(SlashCommandContext context, DiscordGuild guild, int station, int playlistId, int removeOld)
    {
        _logger.CommandRequested(nameof(SwitchPlaylistAsync), context.User.Username);

        AzuraCastEntity? azuraCast = await _lookup.ReadInstanceAsync(context, _logger, guild.Id, AzuraCastIncludes.Stations);
        if (azuraCast is null)
            return;

        AzuraCastStationEntity? azuraCastStation = await _lookup.FindStationAsync(context, _logger, guild.Id, azuraCast, station);
        if (azuraCastStation is null)
            return;

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(azuraCast, azuraCastStation);
        AzuraStation? azuraStation = await _azuraCastApi.GetStationAsync(baseUrl, apiKey, station);
        if (azuraStation is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **station** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
            return;
        }

        IReadOnlyList<AzuraPlaylistState>? states = await _azuraCastApi.SwitchPlaylistsAsync(baseUrl, apiKey, station, playlistId, removeOld is 1);
        if (states is null)
        {
            await context.EditResponseAsync(GeneralTextConstants.PermissionIssue);
            await _botService.SendMessageAsync(azuraCast.Preferences.NotificationChannelId, string.Create(CultureConstants.UserText, $"I don't have the permission to access the **playlists** endpoint on station {station}.\n{_azuraCastApi.AzuraCastPermissionsGuide}"));
            return;
        }

        if (states.Count is 0)
        {
            await context.EditResponseAsync(GeneralTextConstants.PlaylistNotFound);
            return;
        }

        StringBuilder message = new();
        string playlistWord = (states.Count is 1) ? "playlist" : "playlists";
        message.AppendLine(CultureConstants.UserText, $"I switched the {playlistWord} for **{azuraStation.Name}**.");
        foreach (AzuraPlaylistState state in states)
        {
            message.AppendLine(CultureConstants.UserText, $"**{state.PlaylistName}** is now **{FormattingSharedUtils.GetReadableBool(state.PlaylistState, ReadableBools.EnabledDisabled, LetterCase.Lower)}**.");
        }

        await context.EditResponseAsync(message.ToString());
    }
}
