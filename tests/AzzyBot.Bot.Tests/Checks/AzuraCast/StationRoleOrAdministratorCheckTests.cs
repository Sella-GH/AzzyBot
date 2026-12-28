using System.Collections.Generic;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Constants;
using AzzyBot.Bot.Tests.Services.AzuraCast;
using AzzyBot.Data;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Services.General;

using DSharpPlus.Entities;

using Microsoft.EntityFrameworkCore;

using Xunit;

namespace AzzyBot.Bot.Tests.Checks.AzuraCast;

public sealed class StationRoleOrAdministratorCheckTests
{
    private const ulong GuildId = 42;
    private const ulong InstanceAdmin = 10;
    private const ulong StationAdmin = 20;
    private const ulong StationDj = 30;
    private const ulong OtherRole = 40;

    private readonly IDbActions _mockDbActions = DispatchProxy.Create<IDbActions, FakeLookupDbActions>();

    private FakeLookupDbActions Fake
        => Assert.IsType<FakeLookupDbActions>(_mockDbActions, exactMatch: false);

    private async Task<string?> CheckAsync(DiscordPermission permission, ulong roleId)
    {
        HashSet<ulong> roles = [roleId];

        return await new StationRoleOrAdministratorCheck(_mockDbActions).FindRefusalAsync(GuildId, DiscordPermissions.None + permission, roles);
    }

    [Theory]
    [InlineData(InstanceAdmin, true, null)]
    [InlineData(InstanceAdmin, false, null)]
    [InlineData(StationAdmin, true, null)]
    [InlineData(StationDj, true, null)]
    [InlineData(OtherRole, true, GeneralTextConstants.StationRoleOrAdministratorRequired)]
    public async Task ARoleOfTheInstanceOrOfAnyStationPassesAsync(ulong roleId, bool hasStation, string? expected)
    {
        AzuraCastPreferencesEntity instancePreferences = new() { Id = 1, InstanceAdminRoleId = InstanceAdmin };
        AzuraCastEntity azuraCast = new() { Id = 1, Preferences = instancePreferences };
        AzuraCastStationPreferencesEntity stationPreferences = new() { Id = 1, StationAdminRoleId = StationAdmin, StationDjRoleId = StationDj };
        AzuraCastStationEntity station = new() { Id = 1, StationId = 7, AzuraCast = azuraCast, Preferences = stationPreferences };

        // Entity Framework Core puts the station into the collection of its instance, as a read does.
        await using AzzyDbContext database = new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);
        database.Attach<object>((hasStation) ? station : azuraCast);
        Fake.AzuraCast = azuraCast;

        string? refusal = await CheckAsync(DiscordPermission.ManageGuild, roleId);

        Assert.Equal(expected, refusal);
        Assert.Equal(GuildId, Assert.Single(Fake.Reads)[0]);
    }

    [Theory]
    [InlineData(DiscordPermission.Administrator, null)]
    [InlineData(DiscordPermission.ManageGuild, GeneralTextConstants.AdministratorRequired)]
    public async Task WithoutAzuraCastOnlyAnAdministratorPassesAsync(DiscordPermission permission, string? expected)
        => Assert.Equal(expected, await CheckAsync(permission, StationDj));
}
