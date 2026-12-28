using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.AzuraCast;
using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Tests.Commands;
using AzzyBot.Bot.Tests.Services.AzuraCast;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Trees;

using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Autocompletes.AzuraCast;

public sealed class AzuraCastAutocompleteLookupTests
{
    private const ulong GuildId = 42;
    private const ulong InstanceAdmin = 10;
    private const ulong OtherRole = 99;
    private readonly FakeLogger _logger = new();
    private readonly IDbActions _dbActions = DispatchProxy.Create<IDbActions, FakeLookupDbActions>();

    private FakeLookupDbActions Database
        => Assert.IsType<FakeLookupDbActions>(_dbActions, exactMatch: false);

    [Theory]
    [InlineData("dj switch-playlist", InstanceAdmin, true)]
    [InlineData("dj switch-playlist", OtherRole, false)]
    [InlineData("music get-songs-in-playlist", OtherRole, true)]
    public async Task OnlyAMemberWhoMayRunTheCommandGetsSuggestionsAsync(string commandName, ulong roleId, bool expected)
    {
        AzuraCastPreferencesEntity preferences = new() { InstanceAdminRoleId = InstanceAdmin };
        Database.AzuraCast = new() { Preferences = preferences };
        AzuraCastDiscordPermissionCheck check = new(new FakeLogger<AzuraCastDiscordPermissionCheck>(), _dbActions);
        Command command = CommandTree.ReadCommands().Single(c => string.Equals(c.FullName, commandName, StringComparison.Ordinal));
        HashSet<ulong> roles = [roleId];

        bool isAllowed = await AzuraCastAutocompleteLookup.IsAllowedAsync(check, command, GuildId, stationId: null, roles);

        Assert.Equal(expected, isAllowed);
    }

    [Fact]
    public async Task AMissingInstanceIsOnlyLoggedAsync()
    {
        AzuraCastEntity? azuraCast = await AzuraCastAutocompleteLookup.ReadInstanceAsync(_dbActions, _logger, GuildId);

        Assert.Null(azuraCast);
        Assert.Equal(LogLevel.Warning, _logger.LatestRecord.Level);
    }

    [Fact]
    public async Task AStationIsReadWithItsInstanceAndThePreferencesOfTheInstanceAsync()
    {
        AzuraCastStationEntity stored = new();
        Database.Station = stored;

        AzuraCastStationEntity? station = await AzuraCastAutocompleteLookup.ReadStationAsync(_dbActions, _logger, GuildId, 7);

        Assert.Same(stored, station);
        Assert.Equal([GuildId, 7, AzuraCastStationIncludes.Instance | AzuraCastStationIncludes.InstancePreferences], Assert.Single(Database.Reads));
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
