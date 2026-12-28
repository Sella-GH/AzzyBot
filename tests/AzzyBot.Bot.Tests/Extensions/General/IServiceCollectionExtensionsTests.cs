using System;
using System.Collections.Generic;
using System.IO;
using System.Net.Http;
using System.Text;
using System.Threading.Tasks;

using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.CronJobs.General;
using AzzyBot.Bot.CronJobs.MusicStreaming;
using AzzyBot.Bot.Extensions.General;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Services.MusicStreaming;
using AzzyBot.Bot.Settings;
using AzzyBot.Core.Constants;
using AzzyBot.Core.Services.General;
using AzzyBot.Core.Utilities.General;
using AzzyBot.Data.Services.General;

using Lavalink4NET;

using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;

using Xunit;

namespace AzzyBot.Bot.Tests.Extensions.General;

/// <summary>
/// The registration sets the encryption key of the process, which other tests encrypt with, so they do not run at the same time.
/// </summary>
[Collection(nameof(Crypto))]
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

    private static IHost CreateHostWithAllowedPrivateHosts(string json)
    {
        HostApplicationBuilder builder = CreateBuilder(ValidSettings());
        using MemoryStream stream = new(Encoding.UTF8.GetBytes($$$"""{"AzzyBotSettings":{"AllowedPrivateHosts":{{{json}}}}}"""));
        builder.Configuration.AddJsonStream(stream);
        builder.Services.AddAppSettings(builder.Configuration, "AzzyBotSettings.json", isRunningInContainer: false);

        return builder.Build();
    }

    private static NeverStartedHost CreateHost(Dictionary<string, string?> settings)
    {
        HostApplicationBuilder builder = CreateBuilder(settings);
        AzzyBotSettings botSettings = builder.Services.AddAppSettings(builder.Configuration, "AzzyBotSettings.json", isRunningInContainer: false);
        builder.Services.AzzyBotServices(builder.Configuration, builder.Environment, botSettings, usesFastSchedule: false);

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
    public void TheHttpClientTakesNoAnswerAboveTheLimit()
    {
        using NeverStartedHost host = CreateHost(ValidSettings());

        using HttpClient client = host.Services.GetRequiredService<IHttpClientFactory>().CreateClient(SoftwareSharedUtils.GetAppName);

        Assert.Equal(FileSizeConstants.MaxAnswerSize, client.MaxResponseContentBufferSize);
    }

    [Theory]
    [InlineData("", "0", "false", "http://localhost:2333/")]
    [InlineData("lavalink.example.com", "8080", "false", "http://lavalink.example.com:8080/")]
    [InlineData("lavalink.example.com", "443", "true", "https://lavalink.example.com/")]
    public void TheAddressOfLavalinkComesFromItsSettings(string lavalinkHost, string port, string useTls, string expected)
    {
        Dictionary<string, string?> settings = ValidSettings();
        settings["MusicStreamingSettings:LavalinkHost"] = lavalinkHost;
        settings["MusicStreamingSettings:LavalinkPort"] = port;
        settings["MusicStreamingSettings:LavalinkUseTls"] = useTls;
        using NeverStartedHost host = CreateHost(settings);

        AudioServiceOptions options = host.Services.GetRequiredService<IOptions<AudioServiceOptions>>().Value;

        Assert.Equal(expected, options.BaseAddress.AbsoluteUri);
    }

    [Fact]
    public void NoLavalinkSessionIsResumed()
    {
        using NeverStartedHost host = CreateHost(ValidSettings());

        AudioServiceOptions options = host.Services.GetRequiredService<IOptions<AudioServiceOptions>>().Value;

        Assert.False(options.ResumptionOptions.IsEnabled);
    }

    [Theory]
    [InlineData("[]", 0)]
    [InlineData("""["azuracast.lan", "192.168.1.10"]""", 2)]
    public void TheAllowedPrivateHostsAreReadFromAList(string json, int expected)
    {
        using IHost host = CreateHostWithAllowedPrivateHosts(json);

        AzzyBotSettings settings = host.Services.GetRequiredService<IOptions<AzzyBotSettings>>().Value;

        Assert.Equal(expected, settings.AllowedPrivateHosts.Count);
    }

    [Fact]
    public void AnAllowedPrivateHostWithoutBracketsIsRefused()
    {
        using IHost host = CreateHostWithAllowedPrivateHosts("""
            "azuracast.lan"
            """);

        OptionsValidationException exception = Assert.Throws<OptionsValidationException>(() => host.Services.GetRequiredService<IOptions<AzzyBotSettings>>().Value);

        Assert.Equal("""AllowedPrivateHosts is a list, so put its entries in square brackets, like ["azuracast.lan"].""", Assert.Single(exception.Failures));
    }

    [Fact]
    public void AnEncryptionKeyOfTheWrongLengthStopsTheRegistration()
    {
        Dictionary<string, string?> settings = ValidSettings();
        settings["DatabaseSettings:EncryptionKey"] = "short";
        HostApplicationBuilder builder = CreateBuilder(settings);

        Assert.Throws<OptionsValidationException>(() => builder.Services.AddAppSettings(builder.Configuration, "AzzyBotSettings.json", isRunningInContainer: false));
    }

    [Fact]
    public void ANewEncryptionKeyOfTheWrongLengthStopsTheRegistration()
    {
        Dictionary<string, string?> settings = ValidSettings();
        settings["DatabaseSettings:NewEncryptionKey"] = "short";
        HostApplicationBuilder builder = CreateBuilder(settings);

        Assert.Throws<ArgumentException>(() => builder.Services.AddAppSettings(builder.Configuration, "AzzyBotSettings.json", isRunningInContainer: false));
    }
}
