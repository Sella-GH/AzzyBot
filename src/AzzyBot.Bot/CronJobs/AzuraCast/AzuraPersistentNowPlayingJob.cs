using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Entities;
using DSharpPlus.Exceptions;

using Microsoft.Extensions.Logging;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.AzuraCast;

internal sealed class AzuraPersistentNowPlayingJob(ILogger<AzuraPersistentNowPlayingJob> logger, IAzuraCastApiService apiService, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob
{
    private readonly ILogger<AzuraPersistentNowPlayingJob> _logger = logger;
    private readonly IAzuraCastApiService _apiService = apiService;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        try
        {
            IReadOnlyList<AzuraCastEntity> azuraCasts = await _dbActions.ReadAzuraCastsAsync(AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationPreferences | AzuraCastIncludes.Guild, token);
            if (azuraCasts.Count is 0)
                return;

            IEnumerable<AzuraCastStationEntity> stationsToCheck = azuraCasts.Where(static a => a.IsOnline)
                .SelectMany(static a => a.Stations.Where(static s => s.Preferences.NowPlayingEmbedChannelId is > 0));

            foreach (AzuraCastStationEntity station in stationsToCheck)
            {
                token.ThrowIfCancellationRequested();
                await TryUpdateNowPlayingEmbedAsync(station, token);
            }
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }

    /// <summary>
    /// Reports an error of one station, so that the stations after it still get their message.
    /// </summary>
    private async Task TryUpdateNowPlayingEmbedAsync(AzuraCastStationEntity station, CancellationToken token)
    {
        try
        {
            await UpdateNowPlayingEmbedAsync(station, token);
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }

    private Task UpdateNowPlayingEmbedAsync(AzuraCastStationEntity station, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(station);

        return UpdateNowPlayingEmbedCoreAsync(station, token);
    }

    private async Task UpdateNowPlayingEmbedCoreAsync(AzuraCastStationEntity station, CancellationToken token)
    {
        if (station.Preferences.NowPlayingEmbedChannelId is <= 0)
            return;

        DiscordChannel? channel = await _botService.GetDiscordChannelAsync(station.Preferences.NowPlayingEmbedChannelId);
        if (channel is null)
        {
            _logger.DiscordItemNotFound(nameof(DiscordChannel), station.AzuraCast.Guild.UniqueId);
            return;
        }

        (Uri baseUrl, string apiKey) = AzuraCastAccess.ForStation(station.AzuraCast, station);

        AzuraNowPlayingData? nowPlaying = await _apiService.GetNowPlayingAsync(baseUrl, apiKey, station.StationId, cancellationToken: token);
        if (nowPlaying?.IsOnline is not true)
        {
            // Fail-fast: If there's no message to delete, we can skip directly to the end.
            if (station.Preferences.NowPlayingEmbedMessageId is <= 0)
                return;

            DiscordMessage? messageToDelete = null;
            try
            {
                messageToDelete = await channel.GetMessageAsync(station.Preferences.NowPlayingEmbedMessageId);
            }
            catch (NotFoundException)
            {
                _logger.MessageNotFound(station.Preferences.NowPlayingEmbedMessageId, station.Preferences.NowPlayingEmbedChannelId, station.AzuraCast.Guild.UniqueId);
            }

            if (messageToDelete is not null)
                await messageToDelete.DeleteAsync();

            // The message is gone, so a stop does not come between that and the record.
            await _dbActions.UpdateAzuraCastStationPreferencesAsync(station.AzuraCast.Guild.UniqueId, station.StationId, nowPlayingEmbedMessageId: 0, cancellationToken: CancellationToken.None);

            return;
        }

        DiscordEmbed embed = AzuraCastStationEmbeds.BuildAzuraCastMusicNowPlayingEmbed(nowPlaying, _timeProvider.GetLocalNow());
        if (station.Preferences.NowPlayingEmbedMessageId is > 0)
        {
            DiscordMessage? messageToEdit = null;
            try
            {
                messageToEdit = await channel.GetMessageAsync(station.Preferences.NowPlayingEmbedMessageId);
            }
            catch (NotFoundException)
            {
                _logger.MessageNotFound(station.Preferences.NowPlayingEmbedMessageId, station.Preferences.NowPlayingEmbedChannelId, station.AzuraCast.Guild.UniqueId);
            }

            if (messageToEdit is not null)
            {
                await messageToEdit.ModifyAsync(embed: embed);
                return;
            }
        }

        // This should only be reached if the message does not exist.
        DiscordMessage sentMessage = await channel.SendMessageAsync(embed: embed);
        // Without the record the message is posted a second time, so a stop does not come between the two.
        await _dbActions.UpdateAzuraCastStationPreferencesAsync(station.AzuraCast.Guild.UniqueId, station.StationId, nowPlayingEmbedMessageId: sentMessage.Id, cancellationToken: CancellationToken.None);
    }
}
