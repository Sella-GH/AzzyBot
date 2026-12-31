using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Data;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

public sealed class AzuraCastLookupServiceTests
{
    private const ulong GuildId = 42;
    private readonly FakeCommandContext _context = new();
    private readonly FakeLogger _logger = new();
    private readonly IDbActions _dbActions = DispatchProxy.Create<IDbActions, FakeLookupDbActions>();

    private FakeLookupDbActions Database
        => Assert.IsType<FakeLookupDbActions>(_dbActions, exactMatch: false);

    [Fact]
    public async Task TheNormalCaseWorksAndAnInstanceIsReturnedWithItsPreferencesAndWithoutAWordAsync()
    {
        AzuraCastEntity stored = new();
        Database.AzuraCast = stored;
        AzuraCastLookupService lookup = new(_dbActions);

        AzuraCastEntity? azuraCast = await lookup.ReadInstanceAsync(_context, _logger, GuildId, AzuraCastIncludes.Stations, TestContext.Current.CancellationToken);

        Assert.Same(stored, azuraCast);
        Assert.Equal([GuildId, AzuraCastIncludes.Stations | AzuraCastIncludes.Preferences, TestContext.Current.CancellationToken], Assert.Single(Database.Reads));
        Assert.Empty(_context.Answers);
        Assert.Empty(_logger.Collector.GetSnapshot());
    }

    [Fact]
    public async Task AMissingInstanceIsLoggedAndAnsweredAsync()
    {
        AzuraCastLookupService lookup = new(_dbActions);

        AzuraCastEntity? azuraCast = await lookup.ReadInstanceAsync(_context, _logger, GuildId, cancellationToken: TestContext.Current.CancellationToken);

        Assert.Null(azuraCast);
        Assert.Equal(GeneralTextConstants.InstanceNotFound, Assert.Single(_context.Answers));
        Assert.Equal(LogLevel.Warning, _logger.LatestRecord.Level);
    }

    [Fact]
    public async Task AStationThatIsThereIsReturnedWithoutAWordAsync()
    {
        AzuraCastEntity azuraCast = new() { Id = 1 };
        AzuraCastStationEntity stored = new() { Id = 2, StationId = 7, AzuraCastId = azuraCast.Id };
        await using AzzyDbContext database = new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);
        database.Attach(azuraCast);
        database.Attach(stored);
        AzuraCastLookupService lookup = new(_dbActions);

        AzuraCastStationEntity? station = await lookup.FindStationAsync(_context, _logger, GuildId, azuraCast, 7);

        Assert.Same(stored, station);
        Assert.Empty(_context.Answers);
        Assert.Empty(_logger.Collector.GetSnapshot());
    }

    [Fact]
    public async Task AMissingStationIsLoggedAndAnsweredAsync()
    {
        AzuraCastEntity azuraCast = new() { Id = 1 };
        AzuraCastLookupService lookup = new(_dbActions);

        AzuraCastStationEntity? station = await lookup.FindStationAsync(_context, _logger, GuildId, azuraCast, 7);

        Assert.Null(station);
        Assert.Equal(GeneralTextConstants.StationNotFound, Assert.Single(_context.Answers));
        Assert.Equal(LogLevel.Warning, _logger.LatestRecord.Level);
    }
}
