using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Services.Discord;

using Microsoft.Extensions.Logging;

using NCronJob;

namespace AzzyBot.Bot.CronJobs.General;

public sealed class LogfileCleaningJob(ILogger<LogfileCleaningJob> logger, IDiscordBotService botService, TimeProvider timeProvider) : IJob<int?>
{
    private readonly ILogger<LogfileCleaningJob> _logger = logger;
    private readonly IDiscordBotService _botService = botService;
    private readonly TimeProvider _timeProvider = timeProvider;

    public Task RunAsync(IJobExecutionContext<int?> context, CancellationToken token)
    {
        ArgumentNullException.ThrowIfNull(context);

        return RunCoreAsync(context);
    }

    [SuppressMessage("Style", "RUL0013:A catch names the exceptions that it handles", Justification = "A job is the top of its operation, so nobody further up can still report the failure (2026-12-28).")]
    private async Task RunCoreAsync(IJobExecutionContext<int?> context)
    {
        _logger.LogfileCleanupStart();

        try
        {
            if (!Directory.Exists("Logs"))
                Directory.CreateDirectory("Logs");

            if (context.Parameter is not int logDays)
                throw new InvalidOperationException($"{nameof(LogfileCleaningJob)} requires a parameter of type int.");

            List<string> files = [.. Directory.EnumerateFiles("Logs").Where(f => f.Contains("AzzyBot_", StringComparison.OrdinalIgnoreCase) && _timeProvider.GetUtcNow() - new DateTimeOffset(File.GetLastWriteTimeUtc(f)) > TimeSpan.FromDays(logDays))];
            foreach (string file in files)
            {
                File.Delete(file);
            }

            _logger.LogfileCleanupComplete(files.Count);
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            await _botService.LogExceptionAsync(exception, _timeProvider.GetLocalNow());
        }
    }
}
