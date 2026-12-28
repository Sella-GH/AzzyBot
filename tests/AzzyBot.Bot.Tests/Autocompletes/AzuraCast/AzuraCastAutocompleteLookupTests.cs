using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.AzuraCast;
using AzzyBot.Bot.Tests.Services.AzuraCast;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Autocompletes.AzuraCast;

public sealed class AzuraCastAutocompleteLookupTests
{
    private const ulong GuildId = 42;
    private readonly FakeLogger _logger = new();
    private readonly IDbActions _dbActions = DispatchProxy.Create<IDbActions, FakeLookupDbActions>();

    private FakeLookupDbActions Database
        => Assert.IsType<FakeLookupDbActions>(_dbActions, exactMatch: false);

    [Fact]
    public async Task AMissingInstanceIsOnlyLoggedAsync()
    {
        AzuraCastEntity? azuraCast = await AzuraCastAutocompleteLookup.ReadInstanceAsync(_dbActions, _logger, GuildId);

        Assert.Null(azuraCast);
        Assert.Equal(LogLevel.Warning, _logger.LatestRecord.Level);
    }

    [Fact]
    public async Task AStationIsReadWithItsChecksItsInstanceAndThePreferencesOfTheInstanceAsync()
    {
        AzuraCastStationEntity stored = new();
        Database.Station = stored;

        AzuraCastStationEntity? station = await AzuraCastAutocompleteLookup.ReadStationAsync(_dbActions, _logger, GuildId, 7);

        Assert.Same(stored, station);
        Assert.Equal([GuildId, 7, AzuraCastStationIncludes.Checks | AzuraCastStationIncludes.Instance | AzuraCastStationIncludes.InstancePreferences], Assert.Single(Database.Reads));
        Assert.Empty(_logger.Collector.GetSnapshot());
    }

    [Fact]
    public async Task AMissingStationIsOnlyLoggedAsync()
    {
        AzuraCastStationEntity? station = await AzuraCastAutocompleteLookup.ReadStationAsync(_dbActions, _logger, GuildId, 7);

        Assert.Null(station);
        Assert.Equal(LogLevel.Warning, _logger.LatestRecord.Level);
    }
}
