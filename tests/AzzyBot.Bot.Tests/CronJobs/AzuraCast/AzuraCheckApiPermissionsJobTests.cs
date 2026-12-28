using System;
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

public sealed class AzuraCheckApiPermissionsJobTests
{
    private readonly IDbActions _mockDbActions = DispatchProxy.Create<IDbActions, FakeLookupDbActions>();

    private async Task RunAsync(object parameter)
    {
        IJobExecutionContext<object?> stubContext = DispatchProxy.Create<IJobExecutionContext<object?>, FakeJobContext>();
        Assert.IsType<FakeJobContext>(stubContext, exactMatch: false).Parameter = parameter;
        AzuraCheckApiPermissionsJob job = new(DispatchProxy.Create<IAzuraCastApiService, FakeUnusedService>(), _mockDbActions, DispatchProxy.Create<IDiscordBotService, FakeUnusedService>(), TimeProvider.System);

        await job.RunAsync(stubContext, TestContext.Current.CancellationToken);
    }

    [Fact]
    public async Task AJobForOneOfflineInstanceOrStationChecksNoOtherAsync()
    {
        AzuraCastEntity azuraCast = new() { IsOnline = false };
        AzuraCastStationEntity station = new() { AzuraCast = azuraCast };

        await RunAsync(azuraCast);
        await RunAsync(station);

        Assert.Empty(Assert.IsType<FakeLookupDbActions>(_mockDbActions, exactMatch: false).Reads);
    }
}
