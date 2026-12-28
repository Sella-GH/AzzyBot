using System;
using System.Collections.Generic;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Services.AzuraCast;
using AzzyBot.Data;
using AzzyBot.Data.Entities;

using Microsoft.EntityFrameworkCore;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.AzuraCast;

public sealed class AzuraCastStationNumberChangeTests
{
    private const ulong InstanceAdmin = 10;
    private const ulong StationAdmin = 20;

    private static async Task<string?> FindRefusalAsync(int newNumber, ulong roleId)
    {
        AzuraCastPreferencesEntity instancePreferences = new() { Id = 1, InstanceAdminRoleId = InstanceAdmin };
        AzuraCastEntity azuraCast = new() { Id = 1, Preferences = instancePreferences };
        AzuraCastStationPreferencesEntity stationPreferences = new() { Id = 1, StationAdminRoleId = StationAdmin };
        AzuraCastStationEntity station = new() { Id = 2, StationId = 7, AzuraCast = azuraCast, Preferences = stationPreferences };

        // Entity Framework Core puts the station into the collection of its instance, as a read does.
        await using AzzyDbContext database = new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);
        database.Attach(station);
        HashSet<ulong> roles = [roleId];

        return AzuraCastStationNumberChange.FindRefusal(azuraCast, newNumber, roles);
    }

    [Fact]
    public async Task OnlyAnInstanceAdminMayChangeTheNumberAsync()
    {
        string? refusal = await FindRefusalAsync(newNumber: 9, StationAdmin);

        Assert.EndsWith($"Please contact <@&{InstanceAdmin}>.", refusal, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData(0, GeneralTextConstants.ConfigStationNumberTooLow)]
    [InlineData(1, null)]
    [InlineData(7, GeneralTextConstants.ConfigStationNumberTaken)]
    public async Task ANumberThatIsTakenOrBelowOneIsRefusedAsync(int newNumber, string? expected)
    {
        string? refusal = await FindRefusalAsync(newNumber, InstanceAdmin);

        Assert.Equal(expected, refusal);
    }
}
