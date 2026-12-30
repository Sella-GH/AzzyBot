using System;
using System.Linq;
using System.Net.Http;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

[Collection(nameof(Crypto))]
public sealed class AzuraCastPingServiceTests
{
    private readonly FakeLogger<AzuraCastPingService> _mockLogger = new();
    private readonly IAzuraCastApiService _stubApi = DispatchProxy.Create<IAzuraCastApiService, FakeCalls>();
    private readonly IDbActions _mockDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
    private readonly IDiscordBotService _mockBot = DispatchProxy.Create<IDiscordBotService, FakeCalls>();

    private static FakeCalls Fake<T>(T proxy)
        => Assert.IsType<FakeCalls>(proxy, exactMatch: false);

    private static AzuraCastEntity InstanceWithOutagesChannel(string address)
        => new() { BaseUrl = Crypto.Encrypt(address), Guild = new() { UniqueId = 42 }, Preferences = new() { OutagesChannelId = 5 } };

    private AzuraCastPingService CreateService()
        => new(_mockLogger, _stubApi, _mockDbActions, _mockBot);

    [Fact]
    public async Task APingThatIsStoppedReportsNoOutageAsync()
    {
        using CancellationTokenSource stop = new();
        async Task<AzuraStatus?> StopAsync(object?[] args)
        {
            await stop.CancelAsync();

            return await Task.FromCanceled<AzuraStatus?>(stop.Token);
        }

        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetInstanceStatusAsync), StopAsync);
        AzuraCastEntity instance = InstanceWithOutagesChannel("https://example.com/");

        await Assert.ThrowsAnyAsync<OperationCanceledException>(async () => await CreateService().PingInstanceAsync(instance, cancellationToken: stop.Token));

        Assert.Empty(Fake(_mockDbActions).Calls);
        Assert.Empty(Fake(_mockBot).Calls);
        Assert.Empty(_mockLogger.Collector.GetSnapshot());
    }

    [Fact]
    public async Task AnInstanceThatIsBackIsReportedWhenTheBotStopsAsync()
    {
        using CancellationTokenSource stop = new();
        async Task<AzuraStatus?> StopAsync(object?[] args)
        {
            await stop.CancelAsync();

            return new() { Online = true };
        }

        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetInstanceStatusAsync), StopAsync);
        Fake(_mockDbActions).Answer(nameof(IDbActions.UpdateAzuraCastAsync), static args => FakeStoppedWork.ReturnAsync(args, 0));
        Fake(_mockDbActions).Answer(nameof(IDbActions.UpdateAzuraCastChecksAsync), FakeStoppedWork.DoneAsync);
        Fake(_mockBot).Answer(nameof(IDiscordBotService.SendMessageAsync), static _ => Task.FromResult(true));
        AzuraCastEntity instance = InstanceWithOutagesChannel("https://example.com/");

        await Assert.ThrowsAnyAsync<OperationCanceledException>(async () => await CreateService().PingInstanceAsync(instance, cancellationToken: stop.Token));

        Assert.Equal([nameof(IDiscordBotService.SendMessageAsync)], Fake(_mockBot).Calls);
    }

    [Fact]
    public async Task APingThatTheGuardRefusedSaysWhyTheInstanceCountsAsDownAsync()
    {
        // The HTTP client wraps what stops a connection into an exception of its own.
        HttpRequestException refusal = new("The connection failed.", PrivateHostException.ForHost("azuracast.lan"));
        string? message = null;
        Task<bool> SendAsync(object?[] args)
        {
            message = args.OfType<string>().Single();

            return Task.FromResult(true);
        }

        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetInstanceStatusAsync), _ => Task.FromException<AzuraStatus?>(refusal));
        Fake(_mockDbActions).Answer(nameof(IDbActions.UpdateAzuraCastAsync), static args => FakeStoppedWork.ReturnAsync(args, 0));
        Fake(_mockDbActions).Answer(nameof(IDbActions.UpdateAzuraCastChecksAsync), FakeStoppedWork.DoneAsync);
        Fake(_mockBot).Answer(nameof(IDiscordBotService.SendMessageAsync), SendAsync);
        AzuraCastEntity instance = InstanceWithOutagesChannel("http://azuracast.lan/");
        instance.IsOnline = true;

        await CreateService().PingInstanceAsync(instance, cancellationToken: TestContext.Current.CancellationToken);

        Assert.Equal("AzuraCast instance **http://azuracast.lan/** counts as **down**, because the address of `azuracast.lan` is not public and I do not connect to it. If your AzuraCast installation runs in the same network as the bot, the operator of the bot has to allow it with `AllowedPrivateHosts` in the settings file and restart the bot.", message);
    }

    [Fact]
    public async Task AQuietPingSendsNothingWhenTheInstanceIsStillDownAsync()
    {
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetInstanceStatusAsync), static _ => Task.FromException<AzuraStatus?>(new HttpRequestException("The connection failed.")));
        Fake(_mockDbActions).Answer(nameof(IDbActions.UpdateAzuraCastAsync), static args => FakeStoppedWork.ReturnAsync(args, 0));
        Fake(_mockDbActions).Answer(nameof(IDbActions.UpdateAzuraCastChecksAsync), FakeStoppedWork.DoneAsync);

        bool isOnline = await CreateService().PingInstanceAsync(InstanceWithOutagesChannel("https://example.com/"), announcesOutage: false, TestContext.Current.CancellationToken);

        Assert.False(isOnline);
        Assert.Empty(Fake(_mockBot).Calls);
    }

    [Fact]
    public async Task AQuietPingTakesAnUnreadableAnswerForAnInstanceThatIsNotBackAsync()
    {
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetInstanceStatusAsync), static _ => Task.FromException<AzuraStatus?>(new InvalidOperationException("The answer is no status.")));
        Fake(_mockDbActions).Answer(nameof(IDbActions.UpdateAzuraCastChecksAsync), FakeStoppedWork.DoneAsync);

        bool isOnline = await CreateService().PingInstanceAsync(InstanceWithOutagesChannel("https://example.com/"), announcesOutage: false, TestContext.Current.CancellationToken);

        Assert.False(isOnline);
        Assert.Empty(Fake(_mockBot).Calls);
    }
}
