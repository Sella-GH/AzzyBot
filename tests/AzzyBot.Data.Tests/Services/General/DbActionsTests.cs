using System;
using System.Threading.Tasks;

using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Time.Testing;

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

    [Theory]
    [InlineData(1, true)]
    [InlineData(0, false)]
    public async Task ASkipIsClaimedWhenTheLastOneIsOlderThanThePauseAsync(int changedRows, bool expected)
    {
        DateTimeOffset now = new(2026, 12, 30, 12, 0, 0, TimeSpan.Zero);
        RecordingDatabaseInterceptor database = new(changedRows);
        DbActions dbActions = new(NullLogger<DbActions>.Instance, new FakeDbContextFactory(database), new FakeTimeProvider(now));

        bool isClaimed = await dbActions.TryClaimAzuraCastStationSkipAsync(42, 7, TimeSpan.FromSeconds(30), TestContext.Current.CancellationToken);

        Assert.Equal(expected, isClaimed);
        Assert.Equivalent(new object[] { 42m, 7, now.AddSeconds(-30), now }, Assert.Single(database.Commands), strict: true);
        Assert.Contains("\"LastSkipTime\" <= @", Assert.Single(database.CommandTexts), StringComparison.Ordinal);
    }
}
