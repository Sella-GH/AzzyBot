using System;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Logging.General;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.AzuraCast;

public sealed class AzuraRequestJob(ILogger<AzuraRequestJob> logger, IAzuraCastApiService apiService, ICronJobManager cronJobManager, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob<AzuraCustomQueueItem?>
{
    private readonly ILogger<AzuraRequestJob> _logger = logger;
    private readonly IAzuraCastApiService _apiService = apiService;
    private readonly ICronJobManager _cronJobManager = cronJobManager;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task RunAsync(IJobExecutionContext<AzuraCustomQueueItem?> context, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(context);

        return RunCoreAsync(context, token);
    }

    private async Task RunCoreAsync(IJobExecutionContext<AzuraCustomQueueItem?> context, CancellationToken token)
    {
        try
        {
            _logger.BackgroundServiceWorkItem(nameof(RunAsync));

            token.ThrowIfCancellationRequested();

            if (context.Parameter is not AzuraCustomQueueItem queueItem)
                return;

            AzuraCastStationEntity? station = await _dbActions.ReadAzuraCastStationAsync(queueItem.GuildId, queueItem.StationId, AzuraCastStationIncludes.Instance, token);
            if (station is null)
            {
                _logger.DatabaseAzuraCastStationNotFound(queueItem.GuildId, 0, queueItem.StationId);
                return;
            }

            bool requestHasToWait = station.LastRequestTime > queueItem.Timestamp;
            if (requestHasToWait)
            {
                TimeSpan difference = station.LastRequestTime - queueItem.Timestamp;
                _logger.BackgroundServiceSongRequestWaiting(queueItem.RequestId, station.AzuraCast.GuildId, station.AzuraCastId, station.Id, station.StationId, difference.Seconds);
                await Task.Delay(difference, _timeProvider, token);
            }

            try
            {
                // The queue has given the song away, so from here on a stop would lose it or send it without a record.
                await _apiService.RequestSongAsync(queueItem.BaseUri, queueItem.StationId, queueItem.RequestId, CancellationToken.None);
                AzuraCastStationUpdate stationUpdate = new() { UpdateLastRequestTime = true };
                await _dbActions.UpdateAzuraCastStationAsync(queueItem.GuildId, queueItem.StationId, stationUpdate, CancellationToken.None);
                await _dbActions.CreateAzuraCastStationRequestAsync(queueItem.GuildId, queueItem.StationId, queueItem.SongId, cancellationToken: CancellationToken.None);

                _logger.BackgroundServiceSongRequestFinished(queueItem.RequestId, station.AzuraCast.GuildId, station.AzuraCastId, station.Id, station.StationId);
            }
            catch (OperationCanceledException exception)
            {
                // Nothing in this block gets the token of the job, so this is a timeout, also while the bot stops.
                throw new TimeoutException($"The song request {queueItem.RequestId} timed out.", exception);
            }
            catch (HttpRequestException)
            {
                queueItem.Timestamp = _timeProvider.GetUtcNow();
                _cronJobManager.RunAzuraRequestJob(queueItem);

                _logger.BackgroundServiceSongRequestRequeued(queueItem.RequestId, station.AzuraCast.GuildId, station.AzuraCastId, station.Id, station.StationId);
            }
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
