using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;

using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;

using NCronJob;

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
            if (!Directory.Exists(_logsDirectory))
                Directory.CreateDirectory(_logsDirectory);

            if (context.Parameter is not int logDays)
                throw new InvalidOperationException($"{nameof(LogfileCleaningJob)} requires a parameter of type int.");

            List<string> files = [.. Directory.EnumerateFiles(_logsDirectory).Where(f => Path.GetFileName(f).Contains("AzzyBot_", StringComparison.OrdinalIgnoreCase) && _timeProvider.GetUtcNow() - new DateTimeOffset(File.GetLastWriteTimeUtc(f)) > TimeSpan.FromDays(logDays))];
            foreach (string file in files)
            {
                token.ThrowIfCancellationRequested();
                File.Delete(file);
            }

            _logger.LogfileCleanupComplete(files.Count);
        }
        catch (Exception exception) when (exception is not OperationCanceledException || !token.IsCancellationRequested)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
