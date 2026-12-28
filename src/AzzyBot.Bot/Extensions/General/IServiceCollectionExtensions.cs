using System;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.Net;
using System.Net.Http;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Checks.General;
using AzzyBot.Bot.Commands.AzuraCast;
using AzzyBot.Bot.Commands.General;
using AzzyBot.Bot.Commands.MusicStreaming;
using AzzyBot.Bot.Converters.General;
using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.CronJobs.General;
using AzzyBot.Bot.CronJobs.MusicStreaming;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Services.MusicStreaming;
using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Settings.Validators;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Extensions.General;
using AzzyBot.Data.Settings;

using DSharpPlus;
using DSharpPlus.Commands;
using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Processors.SlashCommands.InteractionNamingPolicies;
using DSharpPlus.Extensions;
using DSharpPlus.Interactivity;
using DSharpPlus.Interactivity.Enums;
using DSharpPlus.Interactivity.Extensions;

using Lavalink4NET.Extensions;

using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;

using NCronJob;

namespace AzzyBot.Bot.Extensions.General;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
[SuppressMessage("Maintainability", "CA1506:Avoid excessive class coupling", Justification = "This is the list of everything that the bot registers (2026-12-28).")]
public static class IServiceCollectionExtensions
{
    private static DatabaseSettings ReadDatabaseSettings(IConfiguration configuration)
    {
        DatabaseSettings settings = new() { EncryptionKey = string.Empty };
        configuration.GetSection(nameof(DatabaseSettings)).Bind(settings);
        ThrowIfInvalid(settings, new DatabaseSettingsValidator());

        return settings;
    }

    private static AzzyBotSettings ReadBotSettings(IConfiguration configuration, bool isRunningInContainer)
    {
        AzzyBotSettings settings = new() { BotToken = string.Empty, ServerId = 0, ErrorChannelId = 0, NotificationChannelId = 0 };
        configuration.GetSection(nameof(AzzyBotSettings)).Bind(settings);
        settings.IsRunningInContainer = isRunningInContainer;
        ThrowIfInvalid(settings, new AzzyBotSettingsValidator());

        return settings;
    }

    private static MusicStreamingSettings ReadMusicStreamingSettings(IConfiguration configuration)
    {
        MusicStreamingSettings settings = new();
        configuration.GetSection(nameof(MusicStreamingSettings)).Bind(settings);
        ThrowIfInvalid(settings, new MusicStreamingSettingsValidator());

        return settings;
    }

    /// <summary>
    /// Fails like the options of the host do, so that the start shows the same message.
    /// </summary>
    /// <typeparam name="T">The settings class.</typeparam>
    /// <exception cref="OptionsValidationException">The settings are not valid.</exception>
    private static void ThrowIfInvalid<T>(T settings, IValidateOptions<T> validator)
        where T : class
    {
        ValidateOptionsResult result = validator.Validate(Options.DefaultName, settings);
        if (result.Failed)
            throw new OptionsValidationException(Options.DefaultName, typeof(T), result.Failures);
    }

    extension(IServiceCollection services)
    {
        [SuppressMessage("Minor Vulnerability", "S5332:Clear-text protocols should not be used", Justification = "Lavalink traffic works over HTTP")]
        [SuppressMessage("Maintainability", "CA1506:Avoid excessive class coupling", Justification = "This is the list of everything that the bot registers (2026-12-28).")]
        public void AzzyBotServices(IConfiguration configuration, IHostEnvironment environment, AzzyBotSettings botSettings, bool usesFastSchedule, int logDays = 7)
        {
            ArgumentNullException.ThrowIfNull(configuration);
            ArgumentNullException.ThrowIfNull(environment);
            ArgumentNullException.ThrowIfNull(botSettings);

            // What gets registered depends on the settings, which are read before the container exists (2026-12-28).
            DatabaseSettings dbSettings = ReadDatabaseSettings(configuration);
            MusicStreamingSettings musicSettings = ReadMusicStreamingSettings(configuration);

            // Need to register as Singleton first.
            // Otherwise DI doesn't work properly.
            services.AddSingleton<ICoreServiceHost, CoreServiceHost>().AddHostedService(static s => s.GetRequiredService<ICoreServiceHost>());

            services.AzzyBotDataServices(dbSettings, environment.ContentRootPath);

            services.DiscordClient(botSettings.BotToken);
            services.DiscordClientCommands(botSettings);
            services.DiscordClientInteractivity();

            services.AddSingleton<IDiscordBotService, DiscordBotService>();
            services.AddSingleton<IDiscordBotServiceHost, DiscordBotServiceHost>().AddHostedService(static s => s.GetRequiredService<IDiscordBotServiceHost>());
            services.AddSingleton<ICoreService, CoreService>();

            services.AddSingleton<IPrivateHostGuard, PrivateHostGuard>();
            services.AddHttpClient(SoftwareSharedUtils.GetAppName, static client =>
            {
                client.DefaultRequestHeaders.UserAgent.Add(new(SoftwareSharedUtils.GetAppName, SoftwareSharedUtils.GetAppVersion));
                // HTTP/3 opens its connections without the ConnectCallback and so without the check of the address.
                client.DefaultRequestVersion = HttpVersion.Version20;
                client.DefaultVersionPolicy = HttpVersionPolicy.RequestVersionOrLower;
                client.Timeout = TimeSpan.FromSeconds(30);
                client.MaxResponseContentBufferSize = FileSizeConstants.MaxAnswerSize;
            })
                .ConfigurePrimaryHttpMessageHandler(static provider => new SocketsHttpHandler()
                {
                    AutomaticDecompression = DecompressionMethods.All,
                    ConnectCallback = provider.GetRequiredService<IPrivateHostGuard>().ConnectAsync,
                    ConnectTimeout = TimeSpan.FromSeconds(5),
                    PooledConnectionLifetime = TimeSpan.FromMinutes(5)
                });
            services.TryAddSingleton(TimeProvider.System);
            services.AddSingleton<IWebRequestService, WebRequestService>();
            services.AddSingleton<IUpdaterService, UpdaterService>();

            services.AddSingleton<IAzuraCastApiService, AzuraCastApiService>();
            services.AddSingleton<IAzuraCastFileService, AzuraCastFileService>();
            services.AddSingleton<IAzuraCastLookupService, AzuraCastLookupService>();
            services.AddSingleton<IAzuraCastPingService, AzuraCastPingService>();
            services.AddSingleton<IAzuraCastUpdateService, AzuraCastUpdateService>();
            services.AddNCronJob(options =>
            {
                const string EveryMinute = "* * * * *";
                string every15Minutes = (usesFastSchedule) ? "*/2 * * * *" : "*/15 * * * *";
                string everyHour = (usesFastSchedule) ? "*/3 * * * *" : "0 * * * *";
                string every6Hours = (usesFastSchedule) ? "*/4 * * * *" : "0 */6 * * *";
                string every12Hours = (usesFastSchedule) ? "*/5 * * * *" : "0 */12 * * *";
                string everyDay = (usesFastSchedule) ? "*/6 * * * *" : "0 0 * * *";
                options.AddJob<AzuraCheckApiPermissionsJob>(job => job.WithName(nameof(AzuraCheckApiPermissionsJob)).WithCronExpression(every12Hours));
                options.AddJob<AzuraCheckFileChangesJob>(job => job.WithName(nameof(AzuraCheckFileChangesJob)).WithCronExpression(everyHour));
                options.AddJob<AzuraCheckUpdatesJob>(job => job.WithName(nameof(AzuraCheckUpdatesJob)).WithCronExpression(every6Hours));
                options.AddJob<AzuraPersistentNowPlayingJob>(static job => job.WithName(nameof(AzuraPersistentNowPlayingJob)).WithCronExpression(EveryMinute));
                // This job is not intended to be run at a certain time, it will only be requested!
                options.AddJob<AzuraRequestJob>(static job => job.WithName(nameof(AzuraRequestJob)));
                options.AddJob<AzuraStatusPingJob>(job => job.WithName(nameof(AzuraStatusPingJob)).WithCronExpression(every15Minutes));
                options.AddJob<AzzyBotCheckPermissionsJob>(job => job.WithName(nameof(AzzyBotCheckPermissionsJob)).WithCronExpression(every12Hours));
                options.AddJob<AzzyBotInactiveGuildJob>(job => job.WithName(nameof(AzzyBotInactiveGuildJob)).WithCronExpression(everyDay));
                options.AddJob<AzzyBotUpdateCheckJob>(job => job.WithName(nameof(AzzyBotUpdateCheckJob)).WithCronExpression(every6Hours));
                options.AddJob<DatabaseCleaningJob>(job => job.WithName(nameof(DatabaseCleaningJob)).WithCronExpression(everyDay).RunAtStartup());
                options.AddJob<LogfileCleaningJob>(job => job.WithName(nameof(LogfileCleaningJob)).WithCronExpression(everyDay).WithParameter(logDays).RunAtStartup());
                options.AddJob<MusicStreamingPersistentNowPlayingJob>(static job => job.WithName(nameof(MusicStreamingPersistentNowPlayingJob)).WithCronExpression(EveryMinute));
            });
            services.AddSingleton<ICronJobManager, CronJobManager>();

            services.AddLavalink();
            services.ConfigureLavalink(config =>
            {
                string defaultAddress = (botSettings.IsRunningInContainer)
                    ? "http://AzzyBot-Ms:2333"
                    : "http://localhost:2333";

                Uri baseAddress = new(defaultAddress);
                if (musicSettings is not null)
                {
                    if (!string.IsNullOrWhiteSpace(musicSettings.LavalinkHost) && musicSettings.LavalinkPort is not 0)
                    {
                        baseAddress = new(string.Create(CultureInfo.InvariantCulture, $"http://{musicSettings.LavalinkHost}:{musicSettings.LavalinkPort}"));
                    }
                    else if (!string.IsNullOrWhiteSpace(musicSettings.LavalinkHost) && musicSettings.LavalinkPort is 0)
                    {
                        baseAddress = new($"http://{musicSettings.LavalinkHost}:2333");
                    }
                    else if (string.IsNullOrWhiteSpace(musicSettings.LavalinkHost) && musicSettings.LavalinkPort is not 0)
                    {
                        string host = (botSettings.IsRunningInContainer) ? "AzzyBot-Ms" : "localhost";
                        baseAddress = new(string.Create(CultureInfo.InvariantCulture, $"http://{host}:{musicSettings.LavalinkPort}"));
                    }

                    if (!string.IsNullOrWhiteSpace(musicSettings.LavalinkPassword))
                        config.Passphrase = musicSettings.LavalinkPassword;
                }

                config.BaseAddress = baseAddress;
                config.Label = "AzzyBot";
                config.ReadyTimeout = TimeSpan.FromSeconds(30);
                config.ResumptionOptions = new(TimeSpan.Zero);
            });
            services.AddSingleton<IMusicStreamingService, MusicStreamingService>();
        }

        public AzzyBotSettings AddAppSettings(IConfiguration configuration, string settingsFile, bool isRunningInContainer)
        {
            ArgumentNullException.ThrowIfNull(configuration);

            services.AddOptionsWithValidateOnStart<AzzyBotSettings>()
                .Validate<AzzyBotSettingsValidator>()
                // A single value binds to an empty list without a word, so the hosts that the operator names would be refused.
                .Validate<IConfiguration>(static (_, configuration) => string.IsNullOrEmpty(configuration[ConfigurationPath.Combine(nameof(AzzyBotSettings), nameof(AzzyBotSettings.AllowedPrivateHosts))]), $"""{nameof(AzzyBotSettings.AllowedPrivateHosts)} is a list, so put its entries in square brackets, like ["azuracast.lan"].""")
                .BindConfiguration(nameof(AzzyBotSettings))
                .Configure(settings =>
                {
                    settings.SettingsFile = settingsFile;
                    settings.IsRunningInContainer = isRunningInContainer;
                });

            services.AddOptionsWithValidateOnStart<DatabaseSettings>()
                .Validate<DatabaseSettingsValidator>()
                .BindConfiguration(nameof(DatabaseSettings));

            // A wrong key ends the start while the services are added, before the container exists (2026-12-28).
            DatabaseSettings dbSettings = ReadDatabaseSettings(configuration);
            if (!string.IsNullOrWhiteSpace(dbSettings.NewEncryptionKey) && dbSettings.NewEncryptionKey.Length is not 32)
                throw new ArgumentException($"The {nameof(DatabaseSettings.NewEncryptionKey)} must contain exactly 32 characters!", nameof(settingsFile));

            services.AddOptionsWithValidateOnStart<DiscordStatusSettings>()
                .Validate<DiscordStatusSettingsValidator>()
                .BindConfiguration(nameof(DiscordStatusSettings));

            services.AddOptionsWithValidateOnStart<MusicStreamingSettings>()
                .Validate<MusicStreamingSettingsValidator>()
                .BindConfiguration(nameof(MusicStreamingSettings));

            services.AddOptionsWithValidateOnStart<CoreUpdaterSettings>()
                .Validate<CoreUpdaterValidator>()
                .BindConfiguration(nameof(CoreUpdaterSettings));

            services.AddOptionsWithValidateOnStart<AppStats>()
                .Validate<AppStatsValidator>()
                .BindConfiguration(nameof(AppStats));

            // The services that get registered depend on these, so the caller hands them on.
            return ReadBotSettings(configuration, isRunningInContainer);
        }

        private void DiscordClient(string token)
        {
            services.AddDiscordClient(token, DiscordIntents.Guilds | DiscordIntents.GuildVoiceStates);
            services.ConfigureEventHandlers(static e => e.AddEventHandlers<DiscordGuildsHandler>(ServiceLifetime.Singleton));
        }

        private void DiscordClientCommands(AzzyBotSettings settings)
        {
            services.AddSingleton<DiscordCommandsErrorHandler>();
            CommandsConfiguration commandsConfiguration = new()
            {
                RegisterDefaultCommandProcessors = false,
                UseDefaultCommandErrorHandler = false
            };

            services.AddCommandsExtension
            (
                (serviceProvider, extension) =>
                {
                    DiscordCommandsErrorHandler handler = serviceProvider.GetRequiredService<DiscordCommandsErrorHandler>();

                    extension.CommandErrored += handler.CommandErroredAsync;

                    // Only add admin commands to the main server.
                    extension.AddCommand(typeof(AdminGroup), settings.ServerId);

                    // These commands are for every server.
                    extension.AddCommand(typeof(AzuraCastGroup));
                    extension.AddCommand(typeof(DjGroup));
                    extension.AddCommand(typeof(MusicGroup));
                    extension.AddCommand(typeof(ConfigGroup));
                    extension.AddCommand(typeof(LegalsGroup));
                    extension.AddCommand(typeof(CoreGroup));
                    extension.AddCommand(typeof(PlayerGroup));

#if DEBUG
                    extension.AddCommand(typeof(DebugGroup), settings.ServerId);
#endif

                    extension.AddCheck<AzuraCastDiscordChannelCheck>();
                    extension.AddCheck<AzuraCastDiscordPermissionCheck>();
                    extension.AddCheck<AzuraCastOnlineCheck>();
                    extension.AddCheck<AzuraCastFeatureCheck>();
                    extension.AddCheck<DiscordAdministratorCheck>();
                    extension.AddCheck<ModuleActivatedCheck>();

                    SlashCommandConfiguration slashCommandConfiguration = new()
                    {
                        NamingPolicy = new KebabCaseNamingPolicy()
                    };

                    SlashCommandProcessor slashCommandProcessor = new(slashCommandConfiguration);
                    slashCommandProcessor.AddConverter<Uri>(new UriArgumentConverter());

                    extension.AddProcessor(slashCommandProcessor);
                },
                commandsConfiguration
            );
        }

        private void DiscordClientInteractivity()
        {
            InteractivityConfiguration config = new()
            {
                ResponseBehavior = InteractionResponseBehavior.Ignore,
                ResponseMessage = "This is not a valid option!",
                Timeout = TimeSpan.FromMinutes(15)
            };

            services.AddInteractivityExtension(config);
        }
    }
}
