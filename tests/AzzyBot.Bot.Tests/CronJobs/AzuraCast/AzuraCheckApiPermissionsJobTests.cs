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
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using NCronJob;

using Xunit;

namespace AzzyBot.Bot.Tests.CronJobs.AzuraCast;

public sealed class AzuraCheckApiPermissionsJobTests
{
    private readonly IDbActions _mockDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();

    /// <summary>
    /// The instances and stations that the job checked, in the order of the calls.
    /// </summary>
    private readonly List<object?> _checked = [];

    private static FakeCalls Fake<T>(T proxy)
        => Assert.IsType<FakeCalls>(proxy, exactMatch: false);

    private async Task RunAsync(object? parameter = null)
    {
        Task CheckAsync(object?[] args)
        {
            _checked.Add(args[0]);

            return Task.CompletedTask;
        }

        IAzuraCastApiService mockApi = DispatchProxy.Create<IAzuraCastApiService, FakeCalls>();
        Fake(mockApi).Answer(nameof(IAzuraCastApiService.CheckForApiPermissionsAsync), CheckAsync);
        IJobExecutionContext<object?> stubContext = DispatchProxy.Create<IJobExecutionContext<object?>, FakeJobContext>();
        Assert.IsType<FakeJobContext>(stubContext, exactMatch: false).Parameter = parameter;
        AzuraCheckApiPermissionsJob job = new(mockApi, _mockDbActions, DispatchProxy.Create<IDiscordBotService, FakeUnusedService>(), TimeProvider.System);

        await job.RunAsync(stubContext, TestContext.Current.CancellationToken);
    }

    [Fact]
    public async Task AJobForOneOnlineInstanceOrStationChecksOnlyThatOneAsync()
    {
        AzuraCastEntity azuraCast = new() { IsOnline = true };
        AzuraCastStationEntity station = new() { AzuraCast = azuraCast };

        await RunAsync(azuraCast);
        await RunAsync(station);

        Assert.Equal([azuraCast, station], _checked);
        Assert.Empty(Fake(_mockDbActions).Calls);
    }

    [Fact]
    public async Task AJobForOneOfflineInstanceOrStationChecksNoOtherAsync()
    {
        AzuraCastEntity azuraCast = new() { IsOnline = false };
        AzuraCastStationEntity station = new() { AzuraCast = azuraCast };

        await RunAsync(azuraCast);
        await RunAsync(station);

        Assert.Empty(_checked);
        Assert.Empty(Fake(_mockDbActions).Calls);
    }

    [Fact]
    public async Task TheScheduledJobChecksOnlyTheInstancesThatAreOnlineAsync()
    {
        AzuraCastEntity online = new() { Id = 1, IsOnline = true };
        AzuraCastEntity offline = new() { Id = 2, IsOnline = false };
        IReadOnlyList<AzuraCastEntity> azuraCasts = [online, offline];
        Fake(_mockDbActions).Answer(nameof(IDbActions.ReadAzuraCastsAsync), _ => Task.FromResult(azuraCasts));

        await RunAsync();

        Assert.Equal([online], _checked);
    }

    [Fact]
    public async Task TheScheduledJobReadsWhichChecksAreSwitchedOnAsync()
    {
        AzuraCastIncludes includes = AzuraCastIncludes.None;
        Task<IReadOnlyList<AzuraCastEntity>> ReadAsync(object?[] args)
        {
            includes = args.OfType<AzuraCastIncludes>().Single();

            return Task.FromResult<IReadOnlyList<AzuraCastEntity>>([]);
        }

        Fake(_mockDbActions).Answer(nameof(IDbActions.ReadAzuraCastsAsync), ReadAsync);

        await RunAsync();

        // A check that is not loaded looks like one that is switched off.
        Assert.True(includes.HasFlag(AzuraCastIncludes.Checks | AzuraCastIncludes.StationChecks));
    }
}
