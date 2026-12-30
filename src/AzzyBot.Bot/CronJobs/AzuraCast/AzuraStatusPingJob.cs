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

internal sealed class AzuraStatusPingJob(IAzuraCastPingService pingService, IDbActions dbActions, IDiscordBotService botService, TimeProvider timeProvider) : IJob<AzuraCastEntity?>
{
    private readonly IAzuraCastPingService _pingService = pingService;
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
                await _pingService.PingInstanceAsync(azuraCast, cancellationToken: token);
                return;
            }

            IReadOnlyList<AzuraCastEntity> azuraCasts = await _dbActions.ReadAzuraCastsAsync(AzuraCastIncludes.Checks | AzuraCastIncludes.Preferences | AzuraCastIncludes.Guild, token);
            if (azuraCasts.Count is 0)
                return;

            // Without the status check an instance is only asked whether it is back, so nobody hears again that it is down.
            IEnumerable<AzuraCastEntity> azuraCastsToPing = azuraCasts.Where(static a => a.Checks.ServerStatus || (!a.IsOnline && a.Checks.ServerStatusWhileOffline));
            await Task.WhenAll(azuraCastsToPing.Select(async azuraCast => await _pingService.PingInstanceAsync(azuraCast, azuraCast.Checks.ServerStatus, token)));
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
