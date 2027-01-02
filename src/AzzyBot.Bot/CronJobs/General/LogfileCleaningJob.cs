using System;
using System.IO;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Core.Utilities.General;

using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

using NCronJob;

using SharedCode.Logging;

namespace AzzyBot.Bot.CronJobs.General;

internal sealed class LogfileCleaningJob(ILogger<LogfileCleaningJob> logger, IDiscordBotService botService, IHostEnvironment environment, TimeProvider timeProvider) : IJob<int?>
{
    private readonly ILogger<LogfileCleaningJob> _logger = logger;
    private readonly IDiscordBotService _botService = botService;
    private readonly string _logsDirectory = Path.GetFullPath("Logs", environment.ContentRootPath);
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task RunAsync(IJobExecutionContext<int?> context, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(context);

        return RunCoreAsync(context, token);
    }

    private async Task RunCoreAsync(IJobExecutionContext<int?> context, CancellationToken token)
    {
        _logger.LogfileCleanupStart();

        try
        {
            if (context.Parameter is not int logDays)
                throw new InvalidOperationException($"{nameof(LogfileCleaningJob)} requires a parameter of type int.");

            token.ThrowIfCancellationRequested();
            int deleted = DailyLogFileUtils.DeleteOldFiles(_logsDirectory, LogFileUtils.Prefix, logDays, _timeProvider);

            _logger.LogfileCleanupComplete(deleted);
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
