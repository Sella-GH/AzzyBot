using System;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.IO;
using System.Linq;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Console;

using NReco.Logging.File;

namespace AzzyBot.Core.Extensions.General;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class ILoggingBuilderExtensions
{
    extension(ILoggingBuilder logging)
    {
        public void AzzyBotLogging(string contentRootPath, LogLevel logLevel, TimeProvider timeProvider)
        {
            string logsDirectory = Path.GetFullPath("Logs", contentRootPath);
            if (!Directory.Exists(logsDirectory))
                Directory.CreateDirectory(logsDirectory);

            foreach (string file in Directory.EnumerateFiles(logsDirectory).Where(static f => !Path.GetFileName(f).Contains("AzzyBot_", StringComparison.OrdinalIgnoreCase)))
            {
                File.Delete(file);
            }

            logging.AddConsole();
            logging.AddFile(Path.Join(logsDirectory, "AzzyBot_{0:yyyy-MM-dd}.log"), options =>
            {
                options.UseUtcTimestamp = false;
                options.FormatLogFileName = _ => Path.Join(logsDirectory, string.Create(CultureInfo.InvariantCulture, $"AzzyBot_{timeProvider.GetLocalNow():yyyy-MM-dd}.log"));
                options.FormatLogEntry = (message) =>
                {
                    string logMessage = string.Create(CultureInfo.InvariantCulture, $"[{timeProvider.GetLocalNow():yyyy-MM-dd'T'HH:mm:sszzz}] {message.LogLevel}: {message.LogName}[{message.EventId.Id}] {message.Message}");
                    if (message.Exception is not null)
                        logMessage += Environment.NewLine + message.Exception;

                    return logMessage;
                };
            });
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
            logging.AddSimpleConsole(static config =>
            {
                config.ColorBehavior = LoggerColorBehavior.Enabled;
                config.IncludeScopes = true;
                config.SingleLine = true;
                config.TimestampFormat = "[yyyy-MM-dd'T'HH:mm:sszzz] ";
            });
        }
    }
}
