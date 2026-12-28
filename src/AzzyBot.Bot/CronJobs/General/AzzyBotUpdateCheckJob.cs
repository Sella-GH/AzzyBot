using System;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.General;

internal sealed class AzzyBotUpdateCheckJob(IDiscordBotService botService, IUpdaterService updater, TimeProvider timeProvider) : IJob
{
    private readonly IDiscordBotService _botService = botService;
    private readonly IUpdaterService _updater = updater;
    private readonly TimeProvider _timeProvider = timeProvider;

    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        try
        {
            await _updater.CheckForAzzyUpdatesAsync(token);
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
