#nullable enable

using System;
using System.Globalization;
using System.IO;

using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Console;

using NReco.Logging.File;

namespace SharedCode.Logging;

/// <summary>
/// Adds the daily log file and the console to the logging.
/// </summary>
internal static class LogOutputExtensions
{
    extension(ILoggingBuilder builder)
    {
        /// <summary>
        /// Writes the log into one file for each day, named and timestamped in local time, and deletes old files first.
        /// </summary>
        public ILoggingBuilder AddDailyLogFile(DailyLogOptions options)
        {
            ArgumentNullException.ThrowIfNull(builder);
            ArgumentNullException.ThrowIfNull(options);

            Directory.CreateDirectory(options.Folder);
            if (options.CleanUpDays is not 0)
                DailyLogFileUtils.DeleteOldFiles(options.Folder, options.Prefix, options.CleanUpDays, options.TimeProvider);

            builder.AddFile(GetCurrentPath(options), file =>
            {
                file.UseUtcTimestamp = false;
                file.FileSizeLimitBytes = options.FileSizeLimitBytes;
                file.MaxRollingFiles = options.MaxRollingFiles;

                // Only the name is formatted, because a folder with braces in its name is not a valid format.
                file.FormatLogFileName = _ => GetCurrentPath(options);
                file.FormatLogEntry = message => FormatEntry(in message, options);
            });

            return builder;
        }

        /// <summary>
        /// Writes the log to a coloured console, one line for each entry, and drops an entry when the console queue is full.
        /// </summary>
        public ILoggingBuilder AddOneLineConsole(string timestampFormat)
        {
            ArgumentNullException.ThrowIfNull(builder);
            ArgumentNullException.ThrowIfNull(timestampFormat);

            builder.AddSimpleConsole(console =>
            {
                console.ColorBehavior = LoggerColorBehavior.Enabled;
                console.IncludeScopes = true;
                console.SingleLine = true;
                console.TimestampFormat = timestampFormat;
            });

            builder.Services.Configure<ConsoleLoggerOptions>(static options =>
                options.QueueFullMode = ConsoleLoggerQueueFullMode.DropWrite);

            return builder;
        }
    }

    private static string GetCurrentPath(DailyLogOptions options)
        => Path.Join(options.Folder, DailyLogFileUtils.GetFileName(options.Prefix, options.TimeProvider));

    private static string FormatEntry(in LogMessage message, DailyLogOptions options)
    {
        DateTimeOffset now = options.TimeProvider.GetLocalNow();
        string firstLine = options.FormatFirstLine?.Invoke(message, now)
            ?? string.Create(CultureInfo.InvariantCulture, $"[{now:yyyy-MM-dd HH:mm:ss}] [{message.LogLevel}]: {message.LogName}[{message.EventId.Id}] {message.Message}");

        string? exception = message.Exception?.ToString();

        if (options.CleanText)
        {
            firstLine = LogTextUtils.Clean(firstLine);
            exception = (exception is null) ? null : LogTextUtils.CleanLines(exception);
        }

        return (exception is null) ? firstLine : string.Concat(firstLine, Environment.NewLine, exception);
    }
}
