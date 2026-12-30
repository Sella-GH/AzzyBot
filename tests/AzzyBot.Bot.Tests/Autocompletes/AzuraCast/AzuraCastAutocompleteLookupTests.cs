using System;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Autocompletes.AzuraCast;
using AzzyBot.Bot.Checks.AzuraCast;
using AzzyBot.Bot.Tests.Commands;
using AzzyBot.Bot.Tests.Services.AzuraCast;
using AzzyBot.Data;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Services.General;

using DSharpPlus.Commands.Processors.SlashCommands;
using DSharpPlus.Commands.Trees;

using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Testing;

using Xunit;

namespace AzzyBot.Bot.Tests.Autocompletes.AzuraCast;

public sealed class AzuraCastAutocompleteLookupTests
{
    private const ulong GuildId = 42;
    private const ulong InstanceAdmin = 10;
    private const ulong FirstStationAdmin = 20;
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

    [Theory]
    [InlineData("dj switch-playlist", new ulong[0], new int[0])]
    [InlineData("dj switch-playlist", new[] { FirstStationAdmin }, new[] { 7 })]
    [InlineData("music get-songs-in-playlist", new ulong[0], new[] { 7, 8 })]
    public async Task OnlyTheStationsOnWhichTheMemberMayRunTheCommandAreOfferedAsync(string commandName, IReadOnlyList<ulong> roleIds, IReadOnlyList<int> expected)
    {
        AzuraCastPreferencesEntity preferences = new() { Id = 1, InstanceAdminRoleId = InstanceAdmin };
        AzuraCastEntity azuraCast = new() { Id = 1, Preferences = preferences };
        AzuraCastStationPreferencesEntity firstPreferences = new() { Id = 1, StationAdminRoleId = FirstStationAdmin };
        AzuraCastStationEntity first = new() { Id = 1, StationId = 7, AzuraCast = azuraCast, Preferences = firstPreferences };
        AzuraCastStationPreferencesEntity secondPreferences = new() { Id = 2, StationAdminRoleId = OtherRole };
        AzuraCastStationEntity second = new() { Id = 2, StationId = 8, AzuraCast = azuraCast, Preferences = secondPreferences };

        // Entity Framework Core puts the stations into the collection of their instance, as a read does.
        await using AzzyDbContext database = new(new DbContextOptionsBuilder<AzzyDbContext>().UseNpgsql().Options);
        database.Attach(first);
        database.Attach(second);
        Command command = CommandTree.ReadCommands().Single(c => string.Equals(c.FullName, commandName, StringComparison.Ordinal));
        HashSet<ulong> roles = [.. roleIds];

        IReadOnlyList<AzuraCastStationEntity> stations = AzuraCastAutocompleteLookup.FindAllowedStations(command, azuraCast, roles);

        Assert.Equal(expected, stations.Select(static s => s.StationId));
    }

    [Fact]
    [SuppressMessage("Design", "MA0191:Do not use the null-forgiving operator", Justification = "Each of these members needs a connection to Discord, and the lookup reads none (2026-12-28).")]
    public void WithoutAChosenStationThereIsNone()
    {
        AutoCompleteContext stubContext = new()
        {
            Options = [],
            Arguments = new Dictionary<CommandParameter, object?>(),
            UserInput = null!,
            Interaction = null!,
            Parameter = null!,
            Channel = null!,
            Command = null!,
            Extension = null!,
            ServiceScope = null!,
            User = null!
        };

        Assert.Null(AzuraCastAutocompleteLookup.ReadStationOption(stubContext));
    }

    [Fact]
    public async Task AMissingInstanceIsOnlyLoggedAsync()
    {
        AzuraCastEntity? azuraCast = await AzuraCastAutocompleteLookup.ReadInstanceAsync(_dbActions, _logger, GuildId);

        Assert.Null(azuraCast);
        Assert.Equal(LogLevel.Warning, _logger.LatestRecord.Level);
    }

    [Fact]
    public async Task AStationIsReadWithWhatAPingOfItsInstanceNeedsAsync()
    {
        AzuraCastStationEntity stored = new();
        Database.Station = stored;

        AzuraCastStationEntity? station = await AzuraCastAutocompleteLookup.ReadStationAsync(_dbActions, _logger, GuildId, 7);

        Assert.Same(stored, station);
        Assert.Equal([GuildId, 7, AzuraCastStationIncludes.Instance | AzuraCastStationIncludes.InstancePreferences | AzuraCastStationIncludes.InstanceGuild, CancellationToken.None], Assert.Single(Database.Reads));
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
