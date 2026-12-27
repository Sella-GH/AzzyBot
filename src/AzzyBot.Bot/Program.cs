using System;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Extensions.General;
using AzzyBot.Bot.Logging.General;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Extensions.General;
using AzzyBot.Core.Utilities.General;

using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

using NCronJob;

namespace AzzyBot.Bot;

public static class Program
{
    public static async Task Main(string[] args)
    {
        CultureInfo.DefaultThreadCurrentCulture = CultureConstants.UserText;
        CultureInfo.DefaultThreadCurrentUICulture = CultureConstants.UserText;
        CultureInfo.CurrentCulture = CultureConstants.UserText;
        CultureInfo.CurrentUICulture = CultureConstants.UserText;

        #region Local Methods

        static void ShowSettingsError(OptionsValidationException exception)
        {
            Console.WriteLine(exception.Message);
            if (!HardwareSharedUtils.CheckIfLinuxOs && !Console.IsInputRedirected)
                Console.ReadKey();
        }

        #endregion Local Methods

        #region Parse arguments

        // The .NET base images set this variable in every container.
        bool isRunningInContainer = string.Equals(Environment.GetEnvironmentVariable("DOTNET_RUNNING_IN_CONTAINER"), "true", StringComparison.OrdinalIgnoreCase);

#if DEBUG
        const string DefaultLogLevel = "Debug";
#else
        const string DefaultLogLevel = "Information";
#endif

        LogLevel logLevel;
        int logDays;
        if (isRunningInContainer)
        {
            bool skipWaiting = string.Equals(Environment.GetEnvironmentVariable("SKIP_WAITING"), "true", StringComparison.OrdinalIgnoreCase);
            logLevel = Enum.Parse<LogLevel>(Environment.GetEnvironmentVariable("LOG_LEVEL") ?? "Information", ignoreCase: true);
            logDays = int.Parse(Environment.GetEnvironmentVariable("LOG_RETENTION_DAYS") ?? "7", NumberStyles.Integer, CultureInfo.InvariantCulture);

            // Give the database time to start up.
            if (!skipWaiting)
                await Task.Delay(TimeSpan.FromSeconds(30), TimeProvider.System);
        }
        else
        {
            string? logLevelArgument = args?.FirstOrDefault(static a => a.StartsWith("-LogLevel", StringComparison.OrdinalIgnoreCase))?.Split('=')[1];
            logLevel = Enum.Parse<LogLevel>(logLevelArgument ?? DefaultLogLevel, ignoreCase: true);
            logDays = 7;
        }

        #endregion Parse arguments

        #region Create host builder

        HostApplicationBuilderSettings appSettings = new()
        {
            ContentRootPath = Directory.GetCurrentDirectory(),
#if DEBUG
            EnvironmentName = Environments.Development
#else
            EnvironmentName = Environments.Production
#endif
        };

        HostApplicationBuilder appBuilder = Host.CreateEmptyApplicationBuilder(appSettings);

        #endregion Create host builder

        #region Add logging

        appBuilder.Logging.AzzyBotLogging(logLevel, TimeProvider.System);

        #endregion Add logging

        #region Add configuration

#if DEBUG
        string settingsFilePath = Path.Join("Settings", "AzzyBotSettings-Dev.json");
#else
        string settingsFile = (isRunningInContainer) ? "AzzyBotSettings-Docker.json" : "AzzyBotSettings.json";
        string settingsFilePath = Path.Join("Settings", settingsFile);
#endif

        appBuilder.Configuration.AddAppConfiguration(settingsFilePath);

        #endregion Add configuration

        #region Add services

        // A change of a job has to show within minutes on the machine of a developer, and a container behaves like production.
        bool usesFastSchedule = appBuilder.Environment.IsDevelopment() && !isRunningInContainer;

        try
        {
            appBuilder.Services.AddAppSettings(settingsFilePath, isRunningInContainer);
            appBuilder.Services.AzzyBotServices(usesFastSchedule, logDays);
        }
        catch (OptionsValidationException exception)
        {
            ShowSettingsError(exception);

            return;
        }

        #endregion Add services

        #region Run host

        using IHost app = appBuilder.Build();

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

        await app.ApplyDbMigrationsAsync();
        await app.UseNCronJobAsync();

        // RunAsync disposes the host before the catch block could log.
        try
        {
            await app.StartAsync();
            await app.WaitForShutdownAsync();
        }
        catch (Exception exception)
        {
            // Since .NET 11 a failing background service ends up here as well.
            app.Services.GetRequiredService<ILoggerFactory>().CreateLogger(typeof(Program).FullName!).HostTerminated(exception);
            throw;
        }

        #endregion Run host
    }
}
