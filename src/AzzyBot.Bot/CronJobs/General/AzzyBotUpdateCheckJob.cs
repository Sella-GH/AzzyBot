using System;
using System.Diagnostics.CodeAnalysis;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.General;

public sealed class AzzyBotUpdateCheckJob(IDiscordBotService botService, IUpdaterService updater, TimeProvider timeProvider) : IJob
{
    private readonly IDiscordBotService _botService = botService;
    private readonly IUpdaterService _updater = updater;
    private readonly TimeProvider _timeProvider = timeProvider;

    [SuppressMessage("Style", "RUL0013:A catch names the exceptions that it handles", Justification = "A job is the top of its operation, so nobody further up can still report the failure (2026-12-28).")]
    public async Task RunAsync(IJobExecutionContext context, CancellationToken token)
    {
        try
        {
            await _updater.CheckForAzzyUpdatesAsync();
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
