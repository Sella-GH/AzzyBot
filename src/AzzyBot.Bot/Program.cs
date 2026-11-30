using System;
using System.Diagnostics.CodeAnalysis;
#if DOCKER_DEBUG || DOCKER
using System.Globalization;
#endif
using System.IO;
#if DEBUG || RELEASE
using System.Linq;
#endif
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Extensions;
using AzzyBot.Bot.Logging;
using AzzyBot.Core.Extensions;
using AzzyBot.Core.Utilities;

using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

using NCronJob;

namespace AzzyBot.Bot;

public static class Program
{
#if DEBUG || RELEASE
    public static async Task Main(string[] args)
#else
    public static async Task Main()
#endif
    {
        #region Parse arguments

#if DEBUG || RELEASE
        string? logLevelArg = args?.FirstOrDefault(static a => a.StartsWith("-LogLevel", StringComparison.OrdinalIgnoreCase))?.Split('=')[1];
#endif

#if DEBUG
        LogLevel logLevel = Enum.Parse<LogLevel>(logLevelArg ?? "Debug", ignoreCase: true);
#elif RELEASE
        LogLevel logLevel = Enum.Parse<LogLevel>(logLevelArg ?? "Information", ignoreCase: true);
#endif

#if DEBUG || RELEASE
        const int logDays = 7;
#else
        bool skipWaiting = string.Equals(Environment.GetEnvironmentVariable("SKIP_WAITING"), "true", StringComparison.OrdinalIgnoreCase);
        LogLevel logLevel = Enum.Parse<LogLevel>(Environment.GetEnvironmentVariable("LOG_LEVEL") ?? "Information", ignoreCase: true);
        int logDays = int.Parse(Environment.GetEnvironmentVariable("LOG_RETENTION_DAYS") ?? "7", NumberStyles.Integer, CultureInfo.InvariantCulture);

        // Give the database time to start up
        if (!skipWaiting)
            await Task.Delay(TimeSpan.FromSeconds(30));
#endif

        #endregion Parse arguments

        #region Create host builder

        HostApplicationBuilderSettings appSettings = new()
        {
            ContentRootPath = Directory.GetCurrentDirectory(),
#if DEBUG || DOCKER_DEBUG
            EnvironmentName = Environments.Development
#else
            EnvironmentName = Environments.Production
#endif
        };

        HostApplicationBuilder appBuilder = Host.CreateEmptyApplicationBuilder(appSettings);

        #endregion Create host builder

        #region Add logging

        appBuilder.Logging.AzzyBotLogging(logLevel);

        #endregion Add logging

        #region Add configuration

#if DEBUG || DOCKER_DEBUG
        const string settingsFile = "AzzyBotSettings-Dev.json";
#elif DOCKER
        const string settingsFile = "AzzyBotSettings-Docker.json";
#else
        const string settingsFile = "AzzyBotSettings.json";
#endif
        string settingsFilePath = Path.Combine("Settings", settingsFile);

        appBuilder.Configuration.AddAppConfiguration(settingsFilePath);

        #endregion Add configuration

        #region Add services

        try
        {
            appBuilder.Services.AddAppSettings(settingsFilePath);
            appBuilder.Services.AzzyBotServices(logDays);
        }
        catch (OptionsValidationException ex)
        {
            Console.WriteLine(ex.Message);
            if (!HardwareStats.CheckIfLinuxOs && !Console.IsInputRedirected)
                Console.ReadKey();

            return;
        }

        #endregion Add services

        IHost app = appBuilder.Build();
        await using HostDisposer hostDisposer = new(app);

        // Validate every setting before the database is migrated or any startup job runs, so a broken configuration never touches the data
        try
        {
            await app.Services.GetRequiredService<IAsyncStartupValidator>().ValidateAsync(CancellationToken.None);
        }
        catch (OptionsValidationException ex)
        {
            Console.WriteLine(ex.Message);
            if (!HardwareStats.CheckIfLinuxOs && !Console.IsInputRedirected)
                Console.ReadKey();

            return;
        }

        await app.ApplyDbMigrationsAsync();
        await app.UseNCronJobAsync();

        // RunAsync disposes the host before the catch block could log
        try
        {
            await app.StartAsync();
            await app.WaitForShutdownAsync();
        }
        catch (Exception ex)
        {
            // Since .NET 11 a failing background service ends up here as well
            app.Services.GetRequiredService<ILoggerFactory>().CreateLogger(typeof(Program).FullName!).HostTerminated(ex);
            throw;
        }
    }

    /// <summary>
    /// Disposes the host at the end of <see cref="Main"/> without letting a failing service turn a clean shutdown into a crash.
    /// </summary>
    /// <remarks>
    /// DSharpPlus disconnects the gateway a second time while the DI container disposes the DiscordClient and throws, because it is already disconnected.
    /// Since .NET 11 the container also collects every disposal error into an <see cref="AggregateException"/>, which would replace the original exception of a failed start.
    /// </remarks>
    private sealed class HostDisposer(IHost host) : IAsyncDisposable
    {
        [SuppressMessage("Design", "CA1031:Do not catch general exception types", Justification = "Disposal errors at process exit must not hide the real outcome, they are reported on stderr.")]
        public async ValueTask DisposeAsync()
        {
            try
            {
                if (host is IAsyncDisposable asyncHost)
                {
                    await asyncHost.DisposeAsync();
                }
                else
                {
                    host.Dispose();
                }
            }
            catch (Exception ex)
            {
                await Console.Error.WriteLineAsync($"Ignored an error while disposing the services: {ex.Message}");
            }
        }
    }
}
