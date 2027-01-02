using System;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.IO;

using AzzyBot.Core.Utilities.General;

using Microsoft.Extensions.Logging;

using SharedCode.Logging;

namespace AzzyBot.Core.Extensions.General;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class ILoggingBuilderExtensions
{
    /// <summary>
    /// Below the largest file that the bot sends to Discord, so the command that shows a log can send every one.
    /// </summary>
    private const long FileSizeLimitBytes = 9 * 1024 * 1024;
    private const int MaxFilesPerDay = 30;

    extension(ILoggingBuilder logging)
    {
        public void AzzyBotLogging(string contentRootPath, LogLevel logLevel, TimeProvider timeProvider)
        {
            DailyLogOptions logFile = new()
            {
                Folder = Path.GetFullPath("Logs", contentRootPath),
                Prefix = LogFileUtils.Prefix,
                TimeProvider = timeProvider,
                FileSizeLimitBytes = FileSizeLimitBytes,
                MaxRollingFiles = MaxFilesPerDay,
                CleanText = true,
                FormatFirstLine = static (message, now) => string.Create(CultureInfo.InvariantCulture, $"[{now:yyyy-MM-dd'T'HH:mm:sszzz}] {message.LogLevel}: {message.LogName}[{message.EventId.Id}] {message.Message}")
            };

            logging.AddOneLineConsole("[yyyy-MM-dd'T'HH:mm:sszzz] ");
            logging.AddDailyLogFile(logFile);
            LogLevel databaseLevel = (logLevel is LogLevel.Debug) ? LogLevel.Debug : LogLevel.Warning;
            LogLevel migrationsLevel = (logLevel is LogLevel.Debug) ? LogLevel.Debug : LogLevel.Information;
            logging.AddFilter("Microsoft.EntityFrameworkCore.ChangeTracking", LogLevel.Warning);
            logging.AddFilter("Microsoft.EntityFrameworkCore.Database", databaseLevel);
            logging.AddFilter("Microsoft.EntityFrameworkCore.Database.Connection", LogLevel.Warning);
            logging.AddFilter("Microsoft.EntityFrameworkCore.Database.Command", databaseLevel);
            logging.AddFilter("Microsoft.EntityFrameworkCore.Database.Transaction", LogLevel.Warning);
            logging.AddFilter("Microsoft.EntityFrameworkCore.Infrastructure", databaseLevel);
            logging.AddFilter("Microsoft.EntityFrameworkCore.Migrations", migrationsLevel);
            logging.AddFilter("Microsoft.EntityFrameworkCore.Query", LogLevel.Warning);
            logging.AddFilter("Microsoft.Extensions.Hosting", LogLevel.Warning);
            logging.AddFilter("Microsoft.Extensions.Http.DefaultHttpClientFactory", LogLevel.Warning);
            logging.AddFilter("Microsoft.Hosting.Lifetime", LogLevel.Warning);
            logging.AddFilter("System.Net.Http.HttpClient.Default.ClientHandler", LogLevel.Warning);
            logging.AddFilter("System.Net.Http.HttpClient.Default.LogicalHandler", LogLevel.Warning);
            logging.SetMinimumLevel(logLevel);
        }
    }
}
