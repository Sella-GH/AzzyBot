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

    [Theory]
    [InlineData(true, true, 1)]
    [InlineData(false, true, 0)]
    [InlineData(false, false, 1)]
    public async Task AnInstanceIsLeftOutOnlyWhenTheStatusCheckFoundItOfflineAsync(bool isOnline, bool serverStatus, int expected)
    {
        AzuraCastChecksEntity instanceChecks = new() { Id = 1, ServerStatus = serverStatus };
        AzuraCastEntity azuraCast = new() { Id = 1, IsOnline = isOnline, Checks = instanceChecks };
        AzuraCastStationChecksEntity stationChecks = new() { Id = 1, FileChanges = true };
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
        AzuraCheckFileChangesJob job = new(mockFileService, stubDbActions, DispatchProxy.Create<IDiscordBotService, FakeUnusedService>(), TimeProvider.System);

        await job.RunAsync(stubContext, TestContext.Current.CancellationToken);

        Assert.Equal(expected, Fake(mockFileService).Calls.Count);
    }
}
