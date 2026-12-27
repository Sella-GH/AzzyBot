using System;
using System.Diagnostics.CodeAnalysis;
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

    [SuppressMessage("Style", "RUL0013:A catch names the exceptions that it handles", Justification = "A job is the top of its operation, so nobody further up can still report the failure (2026-12-28).")]
    private async Task RunCoreAsync(IJobExecutionContext<AzuraCustomQueueItem?> context, CancellationToken token)
    {
        try
        {
            _logger.BackgroundServiceWorkItem(nameof(RunAsync));

            token.ThrowIfCancellationRequested();

            if (context.Parameter is not AzuraCustomQueueItem queueItem)
                return;

            AzuraCastStationEntity? station = await _dbActions.ReadAzuraCastStationAsync(queueItem.GuildId, queueItem.StationId, AzuraCastStationIncludes.Instance);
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
                await _apiService.RequestSongAsync(queueItem.BaseUri, queueItem.StationId, queueItem.RequestId);
                AzuraCastStationUpdate stationUpdate = new() { UpdateLastRequestTime = true };
                await _dbActions.UpdateAzuraCastStationAsync(queueItem.GuildId, queueItem.StationId, stationUpdate);
                await _dbActions.CreateAzuraCastStationRequestAsync(queueItem.GuildId, queueItem.StationId, queueItem.SongId);

                _logger.BackgroundServiceSongRequestFinished(queueItem.RequestId, station.AzuraCast.GuildId, station.AzuraCastId, station.Id, station.StationId);
            }
            catch (HttpRequestException)
            {
                queueItem.Timestamp = _timeProvider.GetUtcNow();
                _cronJobManager.RunAzuraRequestJob(queueItem);

                _logger.BackgroundServiceSongRequestRequeued(queueItem.RequestId, station.AzuraCast.GuildId, station.AzuraCastId, station.Id, station.StationId);
            }
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
