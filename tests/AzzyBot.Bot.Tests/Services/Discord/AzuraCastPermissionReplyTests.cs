using System;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Services.Discord;
using AzzyBot.Data;
using AzzyBot.Data.Entities;

using Microsoft.EntityFrameworkCore;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.Discord;

public sealed class AzuraCastPermissionReplyTests
{
    private static async Task<AzuraCastEntity> CreateInstanceAsync(ulong djRoleId)
    {
        AzuraCastPreferencesEntity instancePreferences = new() { Id = 1, InstanceAdminRoleId = 10 };
        AzuraCastEntity azuraCast = new() { Id = 1, Preferences = instancePreferences };
        AzuraCastStationPreferencesEntity stationPreferences = new() { Id = 1, StationAdminRoleId = 20, StationDjRoleId = djRoleId };
        AzuraCastStationEntity station = new() { Id = 2, StationId = 7, AzuraCast = azuraCast, Preferences = stationPreferences };

        // Entity Framework Core puts the station into the collection of its instance, as a read does.
        await using AzzyDbContext database = new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);
        database.Attach(station);

        return azuraCast;
    }

    [Theory]
    [InlineData("Instance", 30, 10)]
    [InlineData("Station:7", 30, 20)]
    [InlineData("DJ:7", 30, 30)]
    [InlineData("DJ:7", 0, 20)]
    [InlineData("Station:0", 30, 10)]
    public async Task ARefusalNamesTheRoleToContactAsync(string checkMessage, ulong djRoleId, ulong expectedRoleId)
    {
        AzuraCastEntity azuraCast = await CreateInstanceAsync(djRoleId);

        string reply = AzuraCastPermissionReply.Build(checkMessage, azuraCast);

        Assert.EndsWith($"Please contact <@&{expectedRoleId}>.", reply, StringComparison.Ordinal);
    }

    [Fact]
    public async Task AStationThatIsNotThereIsSaidSoAsync()
    {
        AzuraCastEntity azuraCast = await CreateInstanceAsync(djRoleId: 30);

        string reply = AzuraCastPermissionReply.Build("Station is null!", azuraCast);

        Assert.Equal(GeneralTextConstants.StationNotFound, reply);
    }
}
