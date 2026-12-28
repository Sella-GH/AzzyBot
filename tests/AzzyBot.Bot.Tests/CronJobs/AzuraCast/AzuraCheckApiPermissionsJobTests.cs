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
    private readonly IDbActions _dbActions = DispatchProxy.Create<IDbActions, FakeLookupDbActions>();

    private async Task RunAsync(object parameter)
    {
        IJobExecutionContext<object?> context = DispatchProxy.Create<IJobExecutionContext<object?>, FakeJobContext>();
        Assert.IsType<FakeJobContext>(context, exactMatch: false).Parameter = parameter;
        AzuraCheckApiPermissionsJob job = new(DispatchProxy.Create<IAzuraCastApiService, FakeUnusedService>(), _dbActions, DispatchProxy.Create<IDiscordBotService, FakeUnusedService>(), TimeProvider.System);

        await job.RunAsync(context, TestContext.Current.CancellationToken);
    }

    [Fact]
    public async Task AJobForOneOfflineInstanceOrStationChecksNoOtherAsync()
    {
        AzuraCastEntity azuraCast = new() { IsOnline = false };
        AzuraCastStationEntity station = new() { AzuraCast = azuraCast };

        await RunAsync(azuraCast);
        await RunAsync(station);

        Assert.Empty(Assert.IsType<FakeLookupDbActions>(_dbActions, exactMatch: false).Reads);
    }
}
