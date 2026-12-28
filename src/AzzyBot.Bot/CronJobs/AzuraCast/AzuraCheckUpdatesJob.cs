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

internal sealed class AzuraCheckUpdatesJob(IAzuraCastUpdateService azuraUpdateService, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob<AzuraCastEntity?>
{
    private readonly IAzuraCastUpdateService _azuraUpdateService = azuraUpdateService;
    private readonly IDbActions _dbActions = dbActions;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task RunAsync(IJobExecutionContext<AzuraCastEntity?> context, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(context);

        return RunCoreAsync(context, token);
    }

    private async Task RunCoreAsync(IJobExecutionContext<AzuraCastEntity?> context, CancellationToken token)
    {
        try
        {
            if (context.Parameter is AzuraCastEntity azuraCast)
            {
                await _azuraUpdateService.CheckForAzuraCastUpdatesAsync(azuraCast, forced: true, token);
                return;
            }

            IReadOnlyList<AzuraCastEntity> azuraCasts = await _dbActions.ReadAzuraCastsAsync(AzuraCastIncludes.Checks | AzuraCastIncludes.Preferences | AzuraCastIncludes.Guild, token);
            if (azuraCasts.Count is 0)
                return;

            IEnumerable<AzuraCastEntity> azuraCastsToCheck = azuraCasts.Where(static a => a.IsOnline && a.Checks.Updates);
            await Task.WhenAll(azuraCastsToCheck.Select(async azuraCast => await _azuraUpdateService.CheckForAzuraCastUpdatesAsync(azuraCast, forced: false, token)));
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
