using System;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.Models.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging.Testing;

using NCronJob;

using Xunit;

namespace AzzyBot.Bot.Tests.CronJobs.AzuraCast;

public sealed class AzuraRequestJobTests
{
    private static FakeCalls Fake<T>(T proxy)
        => Assert.IsType<FakeCalls>(proxy, exactMatch: false);

    [Fact]
    public async Task ASongRequestThatIsUnderWayIsFinishedAndRecordedWhenTheBotStopsAsync()
    {
        using CancellationTokenSource stop = new();
        AzuraCustomQueueItem item = new(42, new("https://example.com/"), 7, "request", "song", DateTimeOffset.UnixEpoch);
        AzuraCastStationEntity station = new() { StationId = 7, AzuraCast = new() };
        IJobExecutionContext<AzuraCustomQueueItem?> stubContext = DispatchProxy.Create<IJobExecutionContext<AzuraCustomQueueItem?>, FakeCalls>();
        Fake(stubContext).Answer($"get_{nameof(IJobExecutionContext<>.Parameter)}", _ => item);
        IAzuraCastApiService stubApi = DispatchProxy.Create<IAzuraCastApiService, FakeCalls>();
        async Task StopAsync(object?[] args)
        {
            await stop.CancelAsync();
            await FakeStoppedWork.DoneAsync(args);
        }

        Fake(stubApi).Answer(nameof(IAzuraCastApiService.RequestSongAsync), StopAsync);
        IDbActions mockDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
        Fake(mockDbActions).Answer(nameof(IDbActions.ReadAzuraCastStationAsync), _ => Task.FromResult<AzuraCastStationEntity?>(station));
        Fake(mockDbActions).Answer(nameof(IDbActions.UpdateAzuraCastStationAsync), static args => FakeStoppedWork.ReturnAsync(args, result: true));
        Fake(mockDbActions).Answer(nameof(IDbActions.CreateAzuraCastStationRequestAsync), FakeStoppedWork.DoneAsync);
        AzuraRequestJob job = new(new FakeLogger<AzuraRequestJob>(), stubApi, DispatchProxy.Create<ICronJobManager, FakeCalls>(), mockDbActions, DispatchProxy.Create<IDiscordBotService, FakeCalls>(), TimeProvider.System);

        await job.RunAsync(stubContext, stop.Token);

        Assert.Equal([nameof(IDbActions.ReadAzuraCastStationAsync), nameof(IDbActions.UpdateAzuraCastStationAsync), nameof(IDbActions.CreateAzuraCastStationRequestAsync)], Fake(mockDbActions).Calls);
    }

    [Fact]
    public async Task ASongRequestThatTimesOutWhileTheBotStopsIsReportedAsync()
    {
        using CancellationTokenSource stop = new();
        AzuraCustomQueueItem item = new(42, new("https://example.com/"), 7, "request", "song", DateTimeOffset.UnixEpoch);
        IJobExecutionContext<AzuraCustomQueueItem?> stubContext = DispatchProxy.Create<IJobExecutionContext<AzuraCustomQueueItem?>, FakeCalls>();
        Fake(stubContext).Answer($"get_{nameof(IJobExecutionContext<>.Parameter)}", _ => item);
        AzuraCastStationEntity station = new() { StationId = 7, AzuraCast = new() };
        IAzuraCastApiService stubApi = DispatchProxy.Create<IAzuraCastApiService, FakeCalls>();
        async Task StopAndTimeOutAsync(object?[] args)
        {
            await stop.CancelAsync();

            throw new TaskCanceledException();
        }

        Fake(stubApi).Answer(nameof(IAzuraCastApiService.RequestSongAsync), StopAndTimeOutAsync);
        IDbActions stubDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
        Fake(stubDbActions).Answer(nameof(IDbActions.ReadAzuraCastStationAsync), _ => Task.FromResult<AzuraCastStationEntity?>(station));
        IDiscordBotService mockBot = DispatchProxy.Create<IDiscordBotService, FakeCalls>();
        Fake(mockBot).Answer(nameof(IDiscordBotService.LogExceptionAsync), static _ => Task.CompletedTask);
        AzuraRequestJob job = new(new FakeLogger<AzuraRequestJob>(), stubApi, DispatchProxy.Create<ICronJobManager, FakeCalls>(), stubDbActions, mockBot, TimeProvider.System);

        await job.RunAsync(stubContext, stop.Token);

        Assert.Equal([nameof(IDiscordBotService.LogExceptionAsync)], Fake(mockBot).Calls);
    }

    [Fact]
    public async Task ARequestThatTimesOutIsReportedAsync()
    {
        AzuraCustomQueueItem item = new(42, new("https://example.com/"), 7, "request", "song", DateTimeOffset.UnixEpoch);
        IJobExecutionContext<AzuraCustomQueueItem?> stubContext = DispatchProxy.Create<IJobExecutionContext<AzuraCustomQueueItem?>, FakeCalls>();
        Fake(stubContext).Answer($"get_{nameof(IJobExecutionContext<>.Parameter)}", _ => item);
        IDbActions stubDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
        Fake(stubDbActions).Answer(nameof(IDbActions.ReadAzuraCastStationAsync), static _ => Task.FromException<AzuraCastStationEntity?>(new TaskCanceledException()));
        IDiscordBotService mockBot = DispatchProxy.Create<IDiscordBotService, FakeCalls>();
        Fake(mockBot).Answer(nameof(IDiscordBotService.LogExceptionAsync), static _ => Task.CompletedTask);
        AzuraRequestJob job = new(new FakeLogger<AzuraRequestJob>(), DispatchProxy.Create<IAzuraCastApiService, FakeCalls>(), DispatchProxy.Create<ICronJobManager, FakeCalls>(), stubDbActions, mockBot, TimeProvider.System);

        await job.RunAsync(stubContext, TestContext.Current.CancellationToken);

        Assert.Equal([nameof(IDiscordBotService.LogExceptionAsync)], Fake(mockBot).Calls);
    }
}
