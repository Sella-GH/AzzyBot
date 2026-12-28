using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Data.Models.General;
using AzzyBot.Data.Services.General;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

public sealed class AzuraCastStationModificationTests
{
    [Theory]
    [InlineData(9, true, 9)]
    [InlineData(9, false, null)]
    [InlineData(null, false, 7)]
    public async Task ThePreferencesFollowTheNumberThatTheStationHasThenAsync(int? newNumber, bool storesStation, int? expected)
    {
        IDbActions dbActions = DispatchProxy.Create<IDbActions, FakeLookupDbActions>();
        Assert.IsType<FakeLookupDbActions>(dbActions, exactMatch: false).StoresStation = storesStation;
        AzuraCastStationUpdate update = new() { NewStationId = newNumber };
        int? storedUnder = null;

        await AzuraCastStationModification.StoreAsync(dbActions, guildId: 1, station: 7, update, number =>
        {
            storedUnder = number;
            return Task.CompletedTask;
        });

        Assert.Equal(expected, storedUnder);
    }
}
