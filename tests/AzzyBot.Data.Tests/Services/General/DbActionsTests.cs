using System;
using System.Threading.Tasks;

using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging.Abstractions;

using Xunit;

namespace AzzyBot.Data.Tests.Services.General;

public sealed class DbActionsTests
{
    [Fact]
    public async Task AStationIsDeletedByItsServerAndItsIdAsync()
    {
        RecordingDatabaseInterceptor database = new();
        DbActions dbActions = new(NullLogger<DbActions>.Instance, new FakeDbContextFactory(database), TimeProvider.System);

        await dbActions.DeleteAzuraCastStationAsync(42, 7, TestContext.Current.CancellationToken);

        Assert.Equal([42m, 7], Assert.Single(database.Commands));
    }
}
