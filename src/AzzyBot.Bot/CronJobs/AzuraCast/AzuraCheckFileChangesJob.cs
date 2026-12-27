using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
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

public sealed class AzuraCheckFileChangesJob(IAzuraCastFileService azuraFileService, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob<object?>
{
    private readonly IAzuraCastFileService _azuraFileService = azuraFileService;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task RunAsync(IJobExecutionContext<object?> context, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(context);

        return RunCoreAsync(context);
    }

    [SuppressMessage("Style", "RUL0013:A catch names the exceptions that it handles", Justification = "A job is the top of its operation, so nobody further up can still report the failure (2026-12-28).")]
    private async Task RunCoreAsync(IJobExecutionContext<object?> context)
    {
        try
        {
            IEnumerable<AzuraCastStationEntity> stationsToCheck;

            switch (context.Parameter)
            {
                case AzuraCastEntity azuraCast:
                    stationsToCheck = azuraCast.Stations.Where(static s => s.Checks.FileChanges);
                    await Task.WhenAll(stationsToCheck.Select(_azuraFileService.CheckForFileChangesAsync));
                    return;

                case AzuraCastStationEntity azuraCastStation:
                    await _azuraFileService.CheckForFileChangesAsync(azuraCastStation);
                    return;

                default:
                    break;
            }

            IReadOnlyList<AzuraCastEntity> azuraCasts = await _dbActions.ReadAzuraCastsAsync(AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationChecks | AzuraCastIncludes.Guild);
            if (azuraCasts.Count is 0)
                return;

            stationsToCheck = azuraCasts.SelectMany(static azuraCast => azuraCast.Stations.Where(static s => s.Checks.FileChanges));
            await Task.WhenAll(stationsToCheck.Select(_azuraFileService.CheckForFileChangesAsync));
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
