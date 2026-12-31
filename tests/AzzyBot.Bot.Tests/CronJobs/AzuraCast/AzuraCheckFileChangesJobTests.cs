using System;
using System.Collections.Generic;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.CronJobs.AzuraCast;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Bot.Tests.Services.AzuraCast;
using AzzyBot.Data;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Microsoft.EntityFrameworkCore;

using NCronJob;

using Xunit;

namespace AzzyBot.Bot.Tests.CronJobs.AzuraCast;

public sealed class AzuraCheckFileChangesJobTests
{
    private static FakeCalls Fake<T>(T proxy)
        => Assert.IsType<FakeCalls>(proxy, exactMatch: false);

    private static async Task<int> RunAndCountChecksAsync(bool isOnline, bool fileChanges, bool isScheduled)
    {
        AzuraCastChecksEntity instanceChecks = new() { Id = 1 };
        AzuraCastEntity azuraCast = new() { Id = 1, IsOnline = isOnline, Checks = instanceChecks };
        AzuraCastStationChecksEntity stationChecks = new() { Id = 1, FileChanges = fileChanges };
        AzuraCastStationEntity station = new() { Id = 1, StationId = 7, AzuraCast = azuraCast, Checks = stationChecks };

        // Entity Framework Core puts the station into the collection of its instance, as a read does.
        await using AzzyDbContext database = new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);
        database.Attach(station);
        IReadOnlyList<AzuraCastEntity> azuraCasts = [azuraCast];
        IDbActions stubDbActions = DispatchProxy.Create<IDbActions, FakeCalls>();
        Fake(stubDbActions).Answer(nameof(IDbActions.ReadAzuraCastsAsync), _ => Task.FromResult(azuraCasts));
        IAzuraCastFileService mockFileService = DispatchProxy.Create<IAzuraCastFileService, FakeCalls>();
        Fake(mockFileService).Answer(nameof(IAzuraCastFileService.CheckForFileChangesAsync), static _ => Task.CompletedTask);
        IJobExecutionContext<object?> stubContext = DispatchProxy.Create<IJobExecutionContext<object?>, FakeJobContext>();
        Assert.IsType<FakeJobContext>(stubContext, exactMatch: false).Parameter = (isScheduled) ? null : azuraCast;
        AzuraCheckFileChangesJob job = new(mockFileService, stubDbActions, DispatchProxy.Create<IDiscordBotService, FakeUnusedService>(), TimeProvider.System);

        await job.RunAsync(stubContext, TestContext.Current.CancellationToken);

        return Fake(mockFileService).Calls.Count;
    }

    [Theory]
    [InlineData(true, true, 1)]
    [InlineData(false, true, 0)]
    [InlineData(true, false, 0)]
    public async Task TheScheduledJobChecksOnlyAnOnlineInstanceWithTheCheckSwitchedOnAsync(bool isOnline, bool fileChanges, int expected)
        => Assert.Equal(expected, await RunAndCountChecksAsync(isOnline, fileChanges, isScheduled: true));

    [Theory]
    [InlineData(true, 1)]
    [InlineData(false, 0)]
    public async Task AJobForOneInstanceChecksOnlyAStationWithTheCheckSwitchedOnAsync(bool fileChanges, int expected)
        => Assert.Equal(expected, await RunAndCountChecksAsync(isOnline: true, fileChanges, isScheduled: false));
}
