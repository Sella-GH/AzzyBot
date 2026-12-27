using System;
using System.Collections.Generic;
using System.Threading.Tasks;

using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.CronJobs.General;
using AzzyBot.Bot.CronJobs.MusicStreaming;
using AzzyBot.Bot.Extensions.General;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Bot.Services.MusicStreaming;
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

    private static NeverStartedHost CreateHost()
    {
        HostApplicationBuilder builder = CreateBuilder(ValidSettings());
        builder.Services.AddAppSettings("AzzyBotSettings.json", isRunningInContainer: false);
        builder.Services.AzzyBotServices(usesFastSchedule: false);

        // Building checks that every constructor finds what it takes. Nothing is started, so nothing uses the network.
        ServiceProviderOptions options = new() { ValidateOnBuild = true, ValidateScopes = true };
        DefaultServiceProviderFactory factory = new(options);
        builder.ConfigureContainer(factory);

        return new(builder.Build());
    }

    [Theory]
    [InlineData(typeof(ICoreServiceHost))]
    [InlineData(typeof(ICoreService))]
    [InlineData(typeof(IDiscordBotServiceHost))]
    [InlineData(typeof(IDiscordBotService))]
    [InlineData(typeof(IWebRequestService))]
    [InlineData(typeof(IUpdaterService))]
    [InlineData(typeof(IAzuraCastApiService))]
    [InlineData(typeof(IAzuraCastFileService))]
    [InlineData(typeof(IAzuraCastPingService))]
    [InlineData(typeof(IAzuraCastUpdateService))]
    [InlineData(typeof(ICronJobManager))]
    [InlineData(typeof(IMusicStreamingService))]
    [InlineData(typeof(IDbActions))]
    [InlineData(typeof(IDbMaintenance))]
    public async Task AServiceOfTheBotResolvesAsync(Type service)
    {
        using NeverStartedHost host = CreateHost();
        await using AsyncServiceScope scope = host.Services.CreateAsyncScope();

        Assert.NotNull(scope.ServiceProvider.GetRequiredService(service));
    }

    [Theory]
    [InlineData(typeof(AzuraCheckApiPermissionsJob))]
    [InlineData(typeof(AzuraCheckFileChangesJob))]
    [InlineData(typeof(AzuraCheckUpdatesJob))]
    [InlineData(typeof(AzuraPersistentNowPlayingJob))]
    [InlineData(typeof(AzuraRequestJob))]
    [InlineData(typeof(AzuraStatusPingJob))]
    [InlineData(typeof(AzzyBotCheckPermissionsJob))]
    [InlineData(typeof(AzzyBotInactiveGuildJob))]
    [InlineData(typeof(AzzyBotUpdateCheckJob))]
    [InlineData(typeof(DatabaseCleaningJob))]
    [InlineData(typeof(LogfileCleaningJob))]
    [InlineData(typeof(MusicStreamingPersistentNowPlayingJob))]
    public async Task AJobOfTheBotResolvesAsync(Type job)
    {
        using NeverStartedHost host = CreateHost();
        await using AsyncServiceScope scope = host.Services.CreateAsyncScope();

        Assert.NotNull(scope.ServiceProvider.GetRequiredService(job));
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
