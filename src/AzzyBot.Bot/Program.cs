using System;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Extensions.General;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Extensions.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;

using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

using NCronJob;

namespace AzzyBot.Bot;

internal static class Program
{
    public static async Task Main(string[] args)
    {
        CultureInfo.DefaultThreadCurrentCulture = CultureConstants.UserText;
        CultureInfo.DefaultThreadCurrentUICulture = CultureConstants.UserText;
        CultureInfo.CurrentCulture = CultureConstants.UserText;
        CultureInfo.CurrentUICulture = CultureConstants.UserText;

        #region Parse arguments

        // The .NET base images set this variable in every container.
        bool isRunningInContainer = string.Equals(Environment.GetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER"), "true", StringComparison.OrdinalIgnoreCase);

#if DEBUG
        const string DefaultLogLevel = "Debug";
#else
        const string DefaultLogLevel = "Information";
#endif

        (LogLevel logLevel, int logDays) = ReadLogSettings(args, isRunningInContainer, DefaultLogLevel);

        // Give the database time to start up.
        if (isRunningInContainer && !string.Equals(Environment.GetEnvironmentVariable("SKIP_WAITING"), "true", StringComparison.OrdinalIgnoreCase))
            await Task.Delay(TimeSpan.FromSeconds(30), TimeProvider.System, CancellationToken.None);

        #endregion Parse arguments

        #region Create host builder

        HostApplicationBuilderSettings appSettings = new()
        {
            ContentRootPath = AppContext.BaseDirectory,
#if DEBUG
            EnvironmentName = Environments.Development
#else
            EnvironmentName = Environments.Production
#endif
        };

        HostApplicationBuilder appBuilder = Host.CreateEmptyApplicationBuilder(appSettings);

        #endregion Create host builder

        #region Add logging

        appBuilder.Logging.AzzyBotLogging(appBuilder.Environment.ContentRootPath, logLevel, TimeProvider.System);

        #endregion Add logging

        #region Add configuration

        // The re-encryption writes the settings file too, so its path is complete and not only the configuration finds it.
        string settingsDirectory = Path.GetFullPath("Settings", appBuilder.Environment.ContentRootPath);
#if DEBUG
        string settingsFilePath = Path.Join(settingsDirectory, "AzzyBotSettings-Dev.json");
#else
        string settingsFile = (isRunningInContainer) ? "AzzyBotSettings-Docker.json" : "AzzyBotSettings.json";
        string settingsFilePath = Path.Join(settingsDirectory, settingsFile);
#endif

        appBuilder.Configuration.AddAppConfiguration(settingsFilePath);

        #endregion Add configuration

        #region Add services

        // A change of a job has to show within minutes on the machine of a developer, and a container behaves like production.
        bool usesFastSchedule = appBuilder.Environment.IsDevelopment() && !isRunningInContainer;

        try
        {
            AzzyBotSettings botSettings = appBuilder.Services.AddAppSettings(appBuilder.Configuration, settingsFilePath, isRunningInContainer);
            appBuilder.Services.AzzyBotServices(appBuilder.Configuration, appBuilder.Environment, botSettings, usesFastSchedule, logDays);
        }
        catch (OptionsValidationException exception)
        {
            ShowSettingsError(exception);

            return;
        }

        #endregion Add services

        #region Run host

        try
        {
            using IHost app = appBuilder.Build();

            await RunHostAsync(app, settingsFilePath);
        }
        finally
        {
            // Only here has the host ended everything that uses the key.
            Crypto.ClearEncryptionKey();
        }

        #endregion Run host
    }

    private static (LogLevel LogLevel, int LogDays) ReadLogSettings(string[]? args, bool isRunningInContainer, string defaultLogLevel)
    {
        if (isRunningInContainer)
        {
            LogLevel containerLevel = Enum.Parse<LogLevel>(Environment.GetEnvironmentVariable("LOG_LEVEL") ?? "Information", ignoreCase: true);
            int logDays = int.Parse(Environment.GetEnvironmentVariable("LOG_RETENTION_DAYS") ?? "7", NumberStyles.Integer, CultureInfo.InvariantCulture);

            return (containerLevel, logDays);
        }

        string? logLevelArgument = args?.FirstOrDefault(static a => a.StartsWith("-LogLevel", StringComparison.OrdinalIgnoreCase))?.Split('=')[1];

        return (Enum.Parse<LogLevel>(logLevelArgument ?? defaultLogLevel, ignoreCase: true), 7);
    }

    private static async Task RunHostAsync(IHost app, string settingsFilePath)
    {
        app.Services.GetRequiredService<ILoggerFactory>().CreateLogger(typeof(Program).FullName!).SettingsFileLoaded(Path.GetFileName(settingsFilePath));

        // Validate the settings before the database or any job is touched.
        try
        {
            await app.Services.GetRequiredService<IAsyncStartupValidator>().ValidateAsync(CancellationToken.None);
        }
        catch (OptionsValidationException exception)
        {
            ShowSettingsError(exception);

            return;
        }

        await app.ApplyDbMigrationsAsync(CancellationToken.None);
        await app.UseNCronJobAsync();

        // RunAsync disposes the host before the catch block could log.
        try
        {
            await app.StartAsync(CancellationToken.None);
            await app.WaitForShutdownAsync(CancellationToken.None);
        }
        catch (OperationCanceledException exception) when (app.Services.GetRequiredService<IHostApplicationLifetime>().ApplicationStopping.IsCancellationRequested)
        {
            // A service that the stop cuts off, such as a connection to Lavalink that is not ready yet, is no failure of the bot.
            app.Services.GetRequiredService<ILoggerFactory>().CreateLogger(typeof(Program).FullName!).HostStoppedEarly(exception);
        }
        catch (Exception exception)
        {
            // Since .NET 11 a failing background service ends up here as well.
            app.Services.GetRequiredService<ILoggerFactory>().CreateLogger(typeof(Program).FullName!).HostTerminated(exception);
            throw;
        }
    }

    private static void ShowSettingsError(OptionsValidationException exception)
    {
        Console.WriteLine(exception.Message);
        if (!HardwareSharedUtils.CheckIfLinuxOs && !Console.IsInputRedirected)
            Console.ReadKey();
    }
}
