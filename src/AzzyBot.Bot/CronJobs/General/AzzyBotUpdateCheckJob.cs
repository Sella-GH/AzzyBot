using System;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.General;

public sealed class AzzyBotUpdateCheckJob(IDiscordBotService botService, IUpdaterService updater) : IJob
{
    private readonly IDiscordBotService _botService = botService;
    private readonly IUpdaterService _updater = updater;

    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        try
        {
            await _updater.CheckForAzzyUpdatesAsync();
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, DateTimeOffset.Now);
        }
    }
}
