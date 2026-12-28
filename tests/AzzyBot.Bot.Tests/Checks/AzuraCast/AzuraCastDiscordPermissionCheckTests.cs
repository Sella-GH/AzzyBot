using System.Collections.Generic;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Enums.AzuraCast;
using AzzyBot.Bot.Tests.Services.AzuraCast;
using AzzyBot.Data;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Checks.AzuraCast;

public sealed class AzuraCastDiscordPermissionCheckTests
{
    private const ulong GuildId = 42;
    private const ulong InstanceAdmin = 10;
    private const ulong FirstStationAdmin = 20;
    private const ulong FirstStationDj = 30;
    private const ulong SecondStationAdmin = 40;
    private const ulong SecondStationDj = 50;

    private readonly IDbActions _mockDbActions = DispatchProxy.Create<IDbActions, FakeLookupDbActions>();

    private async Task<string?> CheckAsync(AzuraCastDiscordPermission[] permissions, int? stationId, params ulong[] memberRoleIds)
    {
        AzuraCastPreferencesEntity instancePreferences = new() { Id = 1, InstanceAdminRoleId = InstanceAdmin };
        AzuraCastEntity azuraCast = new() { Id = 1, Preferences = instancePreferences };
        AzuraCastStationPreferencesEntity firstPreferences = new() { Id = 1, StationAdminRoleId = FirstStationAdmin, StationDjRoleId = FirstStationDj };
        AzuraCastStationEntity first = new() { Id = 1, StationId = 7, AzuraCast = azuraCast, Preferences = firstPreferences };
        AzuraCastStationPreferencesEntity secondPreferences = new() { Id = 2, StationAdminRoleId = SecondStationAdmin, StationDjRoleId = SecondStationDj };
        AzuraCastStationEntity second = new() { Id = 2, StationId = 8, AzuraCast = azuraCast, Preferences = secondPreferences };
        AzuraCastStationPreferencesEntity preferencesWithoutDj = new() { Id = 3, StationAdminRoleId = SecondStationAdmin };
        AzuraCastStationEntity withoutDj = new() { Id = 3, StationId = 6, AzuraCast = azuraCast, Preferences = preferencesWithoutDj };

        // Entity Framework Core puts the stations into the collection of their instance, as a read does.
        await using AzzyDbContext database = new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);
        database.Attach(first);
        database.Attach(second);
        database.Attach(withoutDj);
        Assert.IsType<FakeLookupDbActions>(_mockDbActions, exactMatch: false).AzuraCast = azuraCast;
        AzuraCastDiscordPermissionCheck check = new(new FakeLogger<AzuraCastDiscordPermissionCheck>(), _mockDbActions);
        HashSet<ulong> roles = [.. memberRoleIds];

        return await check.CheckPermissionsAsync(permissions, GuildId, stationId, roles);
    }

    [Theory]
    [InlineData(InstanceAdmin, 7, null, null)]
    [InlineData(FirstStationAdmin, 7, null, null)]
    [InlineData(FirstStationDj, 7, "Station:7", null)]
    [InlineData(SecondStationAdmin, 7, "Station:7", "DJ:7")]
    [InlineData(SecondStationDj, 7, "Station:7", "DJ:7")]
    [InlineData(InstanceAdmin, 0, "Station is null!", "Station is null!")]
    [InlineData(InstanceAdmin, null, null, null)]
    [InlineData(FirstStationAdmin, null, "Station:0", "DJ:0")]
    public async Task TheRoleOfAStationCountsOnlyForThatStationAsync(ulong roleId, int? stationId, string? stationCommand, string? djCommand)
    {
        string? stationRefusal = await CheckAsync([AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup], stationId, roleId);
        string? djRefusal = await CheckAsync([AzuraCastDiscordPermission.StationDJGroup, AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup], stationId, roleId);

        Assert.Equal(stationCommand, stationRefusal);
        Assert.Equal(djCommand, djRefusal);
    }

    [Fact]
    public async Task AStationWithoutADjRoleRefusesAMemberWithoutRolesAsync()
    {
        string? refusal = await CheckAsync([AzuraCastDiscordPermission.StationDJGroup, AzuraCastDiscordPermission.StationAdminGroup, AzuraCastDiscordPermission.InstanceAdminGroup], stationId: 6);

        Assert.Equal("DJ:6", refusal);
    }

    [Fact]
    public async Task TheInstanceIsReadByTheServerOfTheCommandAsync()
    {
        await CheckAsync([AzuraCastDiscordPermission.InstanceAdminGroup], stationId: null, InstanceAdmin);

        object?[] read = Assert.Single(Assert.IsType<FakeLookupDbActions>(_mockDbActions, exactMatch: false).Reads);
        Assert.Equal(GuildId, read[0]);
    }

    [Theory]
    [InlineData(InstanceAdmin, null)]
    [InlineData(FirstStationAdmin, "Instance")]
    public async Task ACommandOfTheInstanceAdminsDoesNotLookUpTheStationAsync(ulong roleId, string? expected)
    {
        string? refusal = await CheckAsync([AzuraCastDiscordPermission.InstanceAdminGroup], stationId: 9, roleId);

        Assert.Equal(expected, refusal);
    }
}
