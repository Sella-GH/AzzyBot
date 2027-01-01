using System;
using System.Collections.Generic;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

[Collection(nameof(Crypto))]
public sealed class AzuraCastUpdateServiceTests
{
    private readonly IAzuraCastApiService _stubApi = DispatchProxy.Create<IAzuraCastApiService, FakeCalls>();
    private readonly IDbActions _mockDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
    private readonly IDiscordBotService _stubBot = DispatchProxy.Create<IDiscordBotService, FakeCalls>();
    private readonly IUpdaterService _stubUpdater = DispatchProxy.Create<IUpdaterService, FakeCalls>();
    private readonly IWebRequestService _stubWeb = DispatchProxy.Create<IWebRequestService, FakeCalls>();

    private static FakeCalls Fake<T>(T proxy)
        => Assert.IsType<FakeCalls>(proxy, exactMatch: false);

    private static AzuraCastEntity Instance(bool showsChangelog)
        => new()
        {
            BaseUrl = Crypto.Encrypt("https://example.com/"),
            AdminApiKey = Crypto.Encrypt("key"),
            Guild = new() { UniqueId = 42 },
            Checks = new() { UpdatesShowChangelog = showsChangelog },
            Preferences = new() { NotificationChannelId = 5 }
        };

    private AzuraCastUpdateService CreateService()
    {
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetUpdatesAsync), static _ => Task.FromResult<string?>("""{"needs_release_update":true}"""));
        Fake(_mockDbActions).Answer(nameof(IDbActions.UpdateAzuraCastChecksAsync), FakeStoppedWork.DoneAsync);

        return new(_stubApi, _mockDbActions, _stubBot, _stubUpdater, _stubWeb, TimeProvider.System);
    }

    [Fact]
    public async Task ANotificationThatIsStoppedBeforeItIsSentIsNotCountedAsync()
    {
        using CancellationTokenSource stop = new();
        Fake(_stubUpdater).Answer($"get_{nameof(IUpdaterService.GitHubHeaders)}", static _ => new Dictionary<string, string>(StringComparer.Ordinal));
        async Task<string?> StopAsync(object?[] args)
        {
            await stop.CancelAsync();

            return await Task.FromCanceled<string?>(stop.Token);
        }

        Fake(_stubWeb).Answer(nameof(IWebRequestService.GetWebAsync), StopAsync);
        AzuraCastEntity instance = Instance(showsChangelog: true);
        AzuraCastUpdateService service = CreateService();

        await Assert.ThrowsAnyAsync<OperationCanceledException>(async () => await service.CheckForAzuraCastUpdatesAsync(instance, forced: true, stop.Token));

        Assert.Empty(Fake(_mockDbActions).Calls);
    }

    [Theory]
    [InlineData(false, 1)]
    [InlineData(true, 0)]
    public async Task OnlyATimeoutAndNoStopIsToldAsAFailedCheckAsync(bool isStopped, int expectedMessages)
    {
        AzuraCastUpdateService service = CreateService();
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetUpdatesAsync), static _ => Task.FromException<string?>(new TaskCanceledException()));
        Fake(_stubBot).Answer(nameof(IDiscordBotService.SendMessageAsync), static _ => Task.FromResult(true));

        Exception? exception = await Record.ExceptionAsync(async () => await service.CheckForAzuraCastUpdatesAsync(Instance(showsChangelog: false), forced: true, new CancellationToken(isStopped)));

        Assert.Equal(isStopped, exception is OperationCanceledException);
        Assert.Equal(expectedMessages, Fake(_stubBot).Calls.Count);
    }

    [Fact]
    public async Task AnUpdateCheckThatAzuraCastDoesNotAnswerIsReportedAsync()
    {
        AzuraCastUpdateService service = CreateService();
        Fake(_stubApi).Answer(nameof(IAzuraCastApiService.GetUpdatesAsync), static _ => Task.FromException<string?>(new AzuraCastRequestException()));
        Fake(_stubBot).Answer(nameof(IDiscordBotService.SendMessageAsync), static _ => Task.FromResult(true));

        await service.CheckForAzuraCastUpdatesAsync(Instance(showsChangelog: false), forced: true, TestContext.Current.CancellationToken);

        Assert.Equal([nameof(IDiscordBotService.SendMessageAsync)], Fake(_stubBot).Calls);
    }

    [Fact]
    public async Task ANotificationThatWasSentIsCountedWhenTheBotStopsAsync()
    {
        using CancellationTokenSource stop = new();
        async Task<bool> StopAsync(object?[] args)
        {
            await stop.CancelAsync();

            return true;
        }

        Fake(_stubBot).Answer(nameof(IDiscordBotService.SendMessageAsync), StopAsync);

        await CreateService().CheckForAzuraCastUpdatesAsync(Instance(showsChangelog: false), forced: true, stop.Token);

        Assert.Equal([nameof(IDbActions.UpdateAzuraCastChecksAsync)], Fake(_mockDbActions).Calls);
    }
}
