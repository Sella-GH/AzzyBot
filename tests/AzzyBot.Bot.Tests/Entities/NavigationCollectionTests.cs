using AzzyBot.Data;
using AzzyBot.Data.Entities;

using Microsoft.EntityFrameworkCore;

using Xunit;

namespace AzzyBot.Bot.Tests.Entities;

public sealed class NavigationCollectionTests
{
    [Fact]
    public void EntityFrameworkCoreFillsTheReadOnlyNavigationCollections()
    {
        // Attaching needs a provider that names the column types, but no database.
        using AzzyDbContext context = new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);
        AzuraCastEntity azuraCast = new() { Id = 1 };
        AzuraCastStationEntity station = new() { Id = 2, AzuraCastId = azuraCast.Id };
        AzuraCastStationRequestEntity request = new() { Id = 3, StationId = station.Id };

        context.Attach(azuraCast);
        context.Attach(station);
        context.Attach(request);

        Assert.Same(station, Assert.Single(azuraCast.Stations));
        Assert.Same(request, Assert.Single(station.Requests));
    }
}
