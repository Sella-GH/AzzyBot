using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Tests.Services.AzuraCast;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using NCronJob;

using Xunit;

namespace AzzyBot.Bot.Tests.CronJobs.AzuraCast;

public sealed class AzuraStatusPingJobTests
{
    private static FakeCalls Fake<T>(T proxy)
        => Assert.IsType<FakeCalls>(proxy, exactMatch: false);

    private static async Task<IReadOnlyList<bool>> RunAndReadAnnouncementsAsync(bool isOnline, bool serverStatus, bool whileOffline)
    {
        List<bool> announcements = [];
        Task<bool> PingAsync(object?[] args)
        {
            announcements.Add(args.OfType<bool>().Single());

            return Task.FromResult(true);
        }

        AzuraCastChecksEntity checks = new() { ServerStatus = serverStatus, ServerStatusWhileOffline = whileOffline };
        AzuraCastEntity azuraCast = new() { IsOnline = isOnline, Checks = checks };
        IReadOnlyList<AzuraCastEntity> azuraCasts = [azuraCast];
        IDbActions stubDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
        Fake(stubDbActions).Answer(nameof(IDbActions.ReadAzuraCastsAsync), _ => Task.FromResult(azuraCasts));
        IAzuraCastPingService stubPing = DispatchProxy.Create<IAzuraCastPingService, FakeCalls>();
        Fake(stubPing).Answer(nameof(IAzuraCastPingService.PingInstanceAsync), PingAsync);
        AzuraStatusPingJob job = new(stubPing, stubDbActions, DispatchProxy.Create<IDiscordBotService, FakeUnusedService>(), TimeProvider.System);

        await job.RunAsync(DispatchProxy.Create<IJobExecutionContext<AzuraCastEntity?>, FakeJobContext>(), TestContext.Current.CancellationToken);

        return announcements;
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task TheNormalCaseWorksAndTheStatusCheckPingsEveryInstanceAndAnnouncesAnOutageAsync(bool isOnline)
        => Assert.Equal([true], await RunAndReadAnnouncementsAsync(isOnline, serverStatus: true, whileOffline: false));

    [Fact]
    public async Task WithoutTheStatusCheckAnOfflineInstanceIsPingedQuietlyAsync()
        => Assert.Equal([false], await RunAndReadAnnouncementsAsync(isOnline: false, serverStatus: false, whileOffline: true));

    [Theory]
    [InlineData(true, true)]
    [InlineData(false, false)]
    public async Task WithoutTheStatusCheckNoOtherInstanceIsPingedAsync(bool isOnline, bool whileOffline)
        => Assert.Empty(await RunAndReadAnnouncementsAsync(isOnline, serverStatus: false, whileOffline));
}
