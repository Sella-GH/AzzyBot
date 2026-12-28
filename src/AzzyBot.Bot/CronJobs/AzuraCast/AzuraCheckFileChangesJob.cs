using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.AzuraCast;

internal sealed class AzuraCheckFileChangesJob(IAzuraCastFileService azuraFileService, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob<object?>
{
    private readonly IAzuraCastFileService _azuraFileService = azuraFileService;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task RunAsync(IJobExecutionContext<object?> context, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(context);

        return RunCoreAsync(context, token);
    }

    private async Task RunCoreAsync(IJobExecutionContext<object?> context, CancellationToken token)
    {
        try
        {
            IEnumerable<AzuraCastStationEntity> stationsToCheck;

            switch (context.Parameter)
            {
                case AzuraCastEntity azuraCast:
                    stationsToCheck = azuraCast.Stations.Where(static s => s.Checks.FileChanges);
                    await Task.WhenAll(stationsToCheck.Select(async station => await _azuraFileService.CheckForFileChangesAsync(station, token)));
                    return;

                case AzuraCastStationEntity azuraCastStation:
                    await _azuraFileService.CheckForFileChangesAsync(azuraCastStation, token);
                    return;

                default:
                    break;
            }

            IReadOnlyList<AzuraCastEntity> azuraCasts = await _dbActions.ReadAzuraCastsAsync(AzuraCastIncludes.Checks | AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationChecks | AzuraCastIncludes.Guild, token);
            if (azuraCasts.Count is 0)
                return;

            // Without the status check nothing brings the mark of an offline instance up to date, so it does not count then.
            stationsToCheck = azuraCasts.Where(static a => a.IsOnline || !a.Checks.ServerStatus).SelectMany(static azuraCast => azuraCast.Stations.Where(static s => s.Checks.FileChanges));
            await Task.WhenAll(stationsToCheck.Select(async station => await _azuraFileService.CheckForFileChangesAsync(station, token)));
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
