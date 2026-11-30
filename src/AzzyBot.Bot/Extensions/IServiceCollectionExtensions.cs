using System;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.Net;
using System.Net.Http;

using AzzyBot.Bot.Commands;
using AzzyBot.Bot.Commands.Checks;
using AzzyBot.Bot.Commands.Converters;
using AzzyBot.Bot.Services;
using AzzyBot.Bot.Services.CronJobs;
using AzzyBot.Bot.Services.DiscordEvents;
using AzzyBot.Bot.Services.Interfaces;
using AzzyBot.Bot.Services.Modules;
using AzzyBot.Bot.Services.Modules.Interfaces;
using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Settings.Validators;
using AzzyBot.Core.Utilities;
using AzzyBot.Data.Extensions;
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

using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;

using NCronJob;

namespace AzzyBot.Bot.Extensions;

[SuppressMessage("Design", "CA1034:Nested types should not be visible", Justification = "https://github.com/dotnet/sdk/issues/51681")]
public static class IServiceCollectionExtensions
{
    extension(IServiceCollection services)
    {
        [SuppressMessage("Minor Vulnerability", "S5332:Clear-text protocols should not be used", Justification = "Lavalink traffic works over HTTP")]
        public void AzzyBotServices(int logDays = 7)
        {
            IServiceProvider serviceProvider = services.BuildServiceProvider();
            DatabaseSettings dbSettings = serviceProvider.GetRequiredService<IOptions<DatabaseSettings>>().Value;
            AzzyBotSettings botSettings = serviceProvider.GetRequiredService<IOptions<AzzyBotSettings>>().Value;
            MusicStreamingSettings musicSettings = serviceProvider.GetRequiredService<IOptions<MusicStreamingSettings>>().Value;

            // Need to register as Singleton first
            // Otherwise DI doesn't work properly
            services.AddSingleton<ICoreServiceHost, CoreServiceHost>().AddHostedService(static s => s.GetRequiredService<ICoreServiceHost>());

            // Register the database services
            services.AzzyBotDataServices(dbSettings);

            services.DiscordClient(botSettings.BotToken);
            services.DiscordClientCommands(botSettings);
            services.DiscordClientInteractivity();

            services.AddSingleton<IDiscordBotService, DiscordBotService>();
            services.AddSingleton<IDiscordBotServiceHost, DiscordBotServiceHost>().AddHostedService(static s => s.GetRequiredService<IDiscordBotServiceHost>());
            services.AddSingleton<ICoreService, CoreService>();

            IHttpClientBuilder httpClient = services.AddHttpClient(SoftwareStats.GetAppName, static c =>
            {
                c.DefaultRequestHeaders.UserAgent.Add(new(SoftwareStats.GetAppName, SoftwareStats.GetAppVersion));
                c.DefaultRequestVersion = HttpVersion.Version11;
                c.DefaultVersionPolicy = HttpVersionPolicy.RequestVersionOrHigher;
                c.Timeout = TimeSpan.FromSeconds(30);
            });
            httpClient.ConfigurePrimaryHttpMessageHandler(static () => new SocketsHttpHandler()
            {
                AutomaticDecompression = DecompressionMethods.All,
                ConnectTimeout = TimeSpan.FromSeconds(5),
                PooledConnectionLifetime = TimeSpan.FromMinutes(5)
            });
            services.AddSingleton<IWebRequestService, WebRequestService>();
            services.AddSingleton<IUpdaterService, UpdaterService>();

            services.AddSingleton<IAzuraCastApiService, AzuraCastApiService>();
            services.AddSingleton<IAzuraCastFileService, AzuraCastFileService>();
            services.AddSingleton<IAzuraCastPingService, AzuraCastPingService>();
            services.AddSingleton<IAzuraCastUpdateService, AzuraCastUpdateService>();
            services.AddNCronJob(o =>
            {
#if DEBUG && !DOCKER_DEBUG
                const string everyMinute = "* * * * *"; // Every minute
                const string every15Minutes = "*/2 * * * *"; // Every 2 minutes
                const string everyHour = "*/3 * * * *"; // Every 3 minutes
                const string every6Hours = "*/4 * * * *"; // Every 4 minutes
                const string every12Hours = "*/5 * * * *"; // Every 5 minutes
                const string everyDay = "*/6 * * * *"; // Every 6 minutes
#else
                const string everyMinute = "* * * * *";
                const string every15Minutes = "*/15 * * * *";
                const string everyHour = "0 * * * *";
                const string every6Hours = "0 */6 * * *";
                const string every12Hours = "0 */12 * * *";
                const string everyDay = "0 0 * * *";
#endif
                o.AddJob<AzuraCheckApiPermissionsJob>(static j => j.WithName(nameof(AzuraCheckApiPermissionsJob)).WithCronExpression(every12Hours));
                o.AddJob<AzuraCheckFileChangesJob>(static j => j.WithName(nameof(AzuraCheckFileChangesJob)).WithCronExpression(everyHour));
                o.AddJob<AzuraCheckUpdatesJob>(static j => j.WithName(nameof(AzuraCheckUpdatesJob)).WithCronExpression(every6Hours));
                o.AddJob<AzuraPersistentNowPlayingJob>(static j => j.WithName(nameof(AzuraPersistentNowPlayingJob)).WithCronExpression(everyMinute));
                o.AddJob<AzuraRequestJob>(static j => j.WithName(nameof(AzuraRequestJob))); // This job is not intended to be run at a certain time, it will only be requested!
                o.AddJob<AzuraStatusPingJob>(static j => j.WithName(nameof(AzuraStatusPingJob)).WithCronExpression(every15Minutes));
                o.AddJob<AzzyBotCheckPermissionsJob>(static j => j.WithName(nameof(AzzyBotCheckPermissionsJob)).WithCronExpression(every12Hours));
                o.AddJob<AzzyBotInactiveGuildJob>(static j => j.WithName(nameof(AzzyBotInactiveGuildJob)).WithCronExpression(everyDay));
                o.AddJob<AzzyBotUpdateCheckJob>(static j => j.WithName(nameof(AzzyBotUpdateCheckJob)).WithCronExpression(every6Hours));
                o.AddJob<DatabaseCleaningJob>(static j => j.WithName(nameof(DatabaseCleaningJob)).WithCronExpression(everyDay).RunAtStartup());
                o.AddJob<LogfileCleaningJob>(j => j.WithName(nameof(LogfileCleaningJob)).WithCronExpression(everyDay).WithParameter(logDays).RunAtStartup());
                o.AddJob<MusicStreamingPersistentNowPlayingJob>(static j => j.WithName(nameof(MusicStreamingPersistentNowPlayingJob)).WithCronExpression(everyMinute));
            });
            services.AddSingleton<ICronJobManager, CronJobManager>();

            services.AddLavalink();
            services.ConfigureLavalink(config =>
            {
#if DOCKER || DOCKER_DEBUG
                Uri baseAddress = new("http://AzzyBot-Ms:2333");
#else
                Uri baseAddress = new("http://localhost:2333");
#endif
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
#if DOCKER || DOCKER_DEBUG
                        baseAddress = new(string.Create(CultureInfo.InvariantCulture, $"http://AzzyBot-Ms:{musicSettings.LavalinkPort}"));
#else
                        baseAddress = new(string.Create(CultureInfo.InvariantCulture, $"http://localhost:{musicSettings.LavalinkPort}"));
#endif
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

        public void AddAppSettings(string settingsFile)
        {
            services.AddOptionsWithValidateOnStart<AzzyBotSettings>()
                .Validate<AzzyBotSettingsValidator>()
                .BindConfiguration(nameof(AzzyBotSettings))
                .Configure(c => c.SettingsFile = settingsFile);

            services.AddOptionsWithValidateOnStart<DatabaseSettings>()
                .Validate<DatabaseSettingsValidator>()
                .BindConfiguration(nameof(DatabaseSettings));

            IServiceProvider sp = services.BuildServiceProvider();
            DatabaseSettings dbSettings = sp.GetRequiredService<IOptions<DatabaseSettings>>().Value;
            if (!string.IsNullOrWhiteSpace(dbSettings.NewEncryptionKey) && dbSettings.NewEncryptionKey.Length is not 32)
                throw new ArgumentException($"The {nameof(DatabaseSettings.NewEncryptionKey)} must contain exactly 32 characters!");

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
        }

        private void DiscordClient(string token)
        {
            services.AddDiscordClient(token, DiscordIntents.Guilds | DiscordIntents.GuildVoiceStates);
            services.ConfigureEventHandlers(static e => e.AddEventHandlers<DiscordGuildsHandler>(ServiceLifetime.Singleton));
        }

        private void DiscordClientCommands(AzzyBotSettings settings)
        {
            services.AddSingleton<DiscordCommandsErrorHandler>();
            services.AddCommandsExtension((sp, c) =>
            {
                DiscordCommandsErrorHandler handler = sp.GetRequiredService<DiscordCommandsErrorHandler>();

                c.CommandErrored += handler.CommandErroredAsync;

                // Only add admin commands to the main server
                c.AddCommand(typeof(AdminCommands.AdminGroup), settings.ServerId);

                // These commands are for every server
                c.AddCommand(typeof(AzuraCastCommands.AzuraCastGroup));
                c.AddCommand(typeof(AzuraCastCommands.DjGroup));
                c.AddCommand(typeof(AzuraCastCommands.MusicGroup));
                c.AddCommand(typeof(ConfigCommands.ConfigGroup));
                c.AddCommand(typeof(ConfigCommands.LegalsGroup));
                c.AddCommand(typeof(CoreCommands.CoreGroup));
                c.AddCommand(typeof(MusicStreamingCommands.PlayerGroup));

#if DEBUG || DOCKER_DEBUG
                c.AddCommand(typeof(DebugCommands.DebugGroup), settings.ServerId);
#endif

                c.AddCheck<AzuraCastDiscordChannelCheck>();
                c.AddCheck<AzuraCastDiscordPermCheck>();
                c.AddCheck<AzuraCastOnlineCheck>();
                c.AddCheck<FeatureAvailableCheck>();
                c.AddCheck<ModuleActivatedCheck>();

                SlashCommandProcessor slashCommandProcessor = new(new SlashCommandConfiguration()
                {
                    NamingPolicy = new KebabCaseNamingPolicy()
                });
                slashCommandProcessor.AddConverter<Uri>(new UriArgumentConverter());

                c.AddProcessor(slashCommandProcessor);
            },
            new CommandsConfiguration()
            {
                RegisterDefaultCommandProcessors = false,
                UseDefaultCommandErrorHandler = false
            });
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
