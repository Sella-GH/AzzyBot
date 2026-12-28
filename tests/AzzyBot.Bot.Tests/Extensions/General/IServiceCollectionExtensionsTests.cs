using System;
using System.Collections.Generic;
using System.Net.Http;
using System.Threading.Tasks;

using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.CronJobs.General;
using AzzyBot.Bot.CronJobs.MusicStreaming;
using AzzyBot.Bot.Extensions.General;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Services.MusicStreaming;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;

using Xunit;

namespace AzzyBot.Bot.Tests.Extensions.General;

public sealed class IServiceCollectionExtensionsTests
{
    private static Dictionary<string, string?> ValidSettings()
        => new(StringComparer.Ordinal)
        {
            ["AzzyBotSettings:BotToken"] = "token",
            ["AzzyBotSettings:ServerId"] = "1",
            ["AzzyBotSettings:ErrorChannelId"] = "2",
            ["AzzyBotSettings:NotificationChannelId"] = "3",
            ["DatabaseSettings:EncryptionKey"] = new('k', 32)
        };

    private static HostApplicationBuilder CreateBuilder(Dictionary<string, string?> settings)
    {
        HostApplicationBuilder builder = Host.CreateEmptyApplicationBuilder(settings: null);
        builder.Configuration.AddInMemoryCollection(settings);

        return builder;
    }

    private static NeverStartedHost CreateHost(Dictionary<string, string?> settings)
    {
        HostApplicationBuilder builder = CreateBuilder(settings);
        builder.Services.AddAppSettings("AzzyBotSettings.json", isRunningInContainer: false);
        builder.Services.AzzyBotServices(usesFastSchedule: false);

        // Building checks that every constructor finds what it takes. Nothing is started, so nothing uses the network.
        ServiceProviderOptions options = new() { ValidateOnBuild = true, ValidateScopes = true };
        DefaultServiceProviderFactory factory = new(options);
        builder.ConfigureContainer(factory);

        return new(builder.Build());
    }

    [Fact]
    public async Task EveryServiceAndJobOfTheBotResolvesAsync()
    {
        Type[] services =
        [
            typeof(ICoreServiceHost),
            typeof(ICoreService),
            typeof(IDiscordBotServiceHost),
            typeof(IDiscordBotService),
            typeof(IWebRequestService),
            typeof(IUpdaterService),
            typeof(IAzuraCastApiService),
            typeof(IAzuraCastFileService),
            typeof(IAzuraCastLookupService),
            typeof(IAzuraCastPingService),
            typeof(IAzuraCastUpdateService),
            typeof(ICronJobManager),
            typeof(IMusicStreamingService),
            typeof(IDbActions),
            typeof(IDbMaintenance),
            typeof(AzuraCheckApiPermissionsJob),
            typeof(AzuraCheckFileChangesJob),
            typeof(AzuraCheckUpdatesJob),
            typeof(AzuraPersistentNowPlayingJob),
            typeof(AzuraRequestJob),
            typeof(AzuraStatusPingJob),
            typeof(AzzyBotCheckPermissionsJob),
            typeof(AzzyBotInactiveGuildJob),
            typeof(AzzyBotUpdateCheckJob),
            typeof(DatabaseCleaningJob),
            typeof(LogfileCleaningJob),
            typeof(MusicStreamingPersistentNowPlayingJob)
        ];
        using NeverStartedHost host = CreateHost(ValidSettings());
        await using AsyncServiceScope scope = host.Services.CreateAsyncScope();

        Assert.All(services, service => Assert.NotNull(scope.ServiceProvider.GetService(service)));
    }

    [Fact]
    public async Task TheHttpClientRefusesAPrivateAddressAsync()
    {
        // Without a notification channel the refusal is only logged, so nothing is sent to Discord.
        Dictionary<string, string?> settings = ValidSettings();
        settings["AzzyBotSettings:NotificationChannelId"] = "0";
        using NeverStartedHost host = CreateHost(settings);
        using HttpClient client = host.Services.GetRequiredService<IHttpClientFactory>().CreateClient(SoftwareSharedUtils.GetAppName);

        HttpRequestException exception = await Assert.ThrowsAsync<HttpRequestException>(async () => await client.GetAsync(new Uri("http://127.0.0.1:9/"), TestContext.Current.CancellationToken));

        Assert.NotNull(PrivateHostException.Find(exception));
        Assert.Equal(HttpVersionPolicy.RequestVersionOrLower, client.DefaultVersionPolicy);
    }

    [Fact]
    public void AnEncryptionKeyOfTheWrongLengthStopsTheRegistration()
    {
        Dictionary<string, string?> settings = ValidSettings();
        settings["DatabaseSettings:EncryptionKey"] = "short";
        HostApplicationBuilder builder = CreateBuilder(settings);

        Assert.Throws<OptionsValidationException>(() => builder.Services.AddAppSettings("AzzyBotSettings.json", isRunningInContainer: false));
    }

    [Fact]
    public void ANewEncryptionKeyOfTheWrongLengthStopsTheRegistration()
    {
        Dictionary<string, string?> settings = ValidSettings();
        settings["DatabaseSettings:NewEncryptionKey"] = "short";
        HostApplicationBuilder builder = CreateBuilder(settings);

        Assert.Throws<ArgumentException>(() => builder.Services.AddAppSettings("AzzyBotSettings.json", isRunningInContainer: false));
    }
}
