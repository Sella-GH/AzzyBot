using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.IntegrationTests.AzuraCast;
using AzzyBot.Bot.IntegrationTests.Discord;
using AzzyBot.Core.Services.General;
using AzzyBot.Data.Entities;
using AzzyBot.Data.Enums.General;
using AzzyBot.Data.Models.General;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.General;

public sealed class ConfigGroupTests(BotFixture bot)
{
    private const int Enable = 1;
    private const int Disable = 2;
    private const int NewStationId = 7;
    private const string NewKey = "no-real-new-key";
    private const string StationKey = "no-real-station-key";

    private static string AdminRole
        => FakeServer.ToText(FakeServer.AdminRoleId);

    private static string StationAdminRole
        => FakeServer.ToText(FakeServer.StationAdminRoleId);

    private static string GeneralChannel
        => FakeServer.ToText(FakeServer.GeneralChannelId);

    private static string NotificationChannel
        => FakeServer.ToText(FakeServer.NotificationChannelId);

    private static SlashCommandCall CreateCall(string name, ulong serverId, Dictionary<string, JsonNode>? options = null, ulong userId = FakeServer.OwnerId)
        => new() { Name = $"config {name}", ServerId = serverId, UserId = userId, ChannelId = FakeServer.GeneralChannelId, Options = options ?? [with(StringComparer.Ordinal)] };

    private static Dictionary<string, JsonNode> CreateInstanceOptions(string adminRole)
        => new(StringComparer.Ordinal)
        {
            ["url"] = $"https://{FakeAzuraCast.Host}/",
            ["api-key"] = NewKey,
            ["instance-admin-group"] = adminRole,
            ["notification-channel"] = NotificationChannel,
            ["outages-channel"] = GeneralChannel,
            ["server-status"] = Enable,
            ["updates"] = Disable,
            ["updates-changelog"] = Enable
        };

    private static Dictionary<string, JsonNode> CreateStationOptions(string adminRole)
        => new(StringComparer.Ordinal)
        {
            ["station"] = NewStationId,
            ["admin-group"] = adminRole,
            ["requests-channel"] = GeneralChannel,
            ["show-playlist"] = Enable,
            ["file-changes"] = Disable,
            ["upload-path"] = "/Requests",
            ["api-key"] = StationKey
        };

    private static Dictionary<string, JsonNode> CreateAddressOptions(string address, string? key)
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["url"] = address, ["notifications-channel"] = GeneralChannel };
        if (key is not null)
            options["api-key"] = key;

        return options;
    }

    private static Dictionary<string, JsonNode> CreateOptionsWithRole(string command, string role)
        => command switch
        {
            "add-azuracast" => CreateInstanceOptions(role),
            "add-azuracast-station" => CreateStationOptions(role),
            "modify-azuracast" => new(StringComparer.Ordinal) { ["instance-admin-group"] = role },
            "modify-azuracast-station" => new(StringComparer.Ordinal) { ["station"] = BotFixture.UploadStationId, ["dj-group"] = role },
            "modify-core" => new(StringComparer.Ordinal) { ["admin-role"] = role },
            _ => throw new ArgumentOutOfRangeException(nameof(command), command, "This command takes no role.")
        };

    private async Task<AzuraCastEntity> ReadInstanceAsync(ulong serverId, CancellationToken cancellationToken)
    {
        const AzuraCastIncludes Includes = AzuraCastIncludes.Checks | AzuraCastIncludes.Preferences | AzuraCastIncludes.Stations | AzuraCastIncludes.StationChecks | AzuraCastIncludes.StationPreferences;

        return await bot.DbActions.ReadAzuraCastAsync(serverId, Includes, cancellationToken) ?? throw new InvalidOperationException("The server has no instance.");
    }

    private async Task<AzuraCastStationEntity> ReadStationAsync(ulong serverId, int station, CancellationToken cancellationToken)
    {
        AzuraCastEntity instance = await ReadInstanceAsync(serverId, cancellationToken);

        return instance.Stations.Single(s => s.StationId == station);
    }

    [Fact]
    public async Task AnInstanceIsStoredOnceTheCoreSettingsAreCompleteAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerAsync(token);
        Dictionary<string, JsonNode> coreOptions = new(StringComparer.Ordinal) { ["admin-role"] = AdminRole, ["admin-channel"] = NotificationChannel };

        JsonObject tooEarly = await bot.RunAsync(CreateCall("add-azuracast", serverId, CreateInstanceOptions(AdminRole)), token);
        JsonObject core = await bot.RunAsync(CreateCall("modify-core", serverId, coreOptions), token);
        FakeInteraction interaction = await bot.SendAsync(CreateCall("add-azuracast", serverId, CreateInstanceOptions(AdminRole)), token);
        JsonObject added = await interaction.WaitForAnswerAsync(token);
        AzuraCastEntity instance = await ReadInstanceAsync(serverId, token);

        Assert.Equal(GeneralTextConstants.CoreSettingsMissing, $"{tooEarly["content"]}");
        Assert.Equal(GeneralTextConstants.CoreSettingsModified, $"{core["content"]}");
        Assert.Equal(GeneralTextConstants.ConfigInstanceAdded, $"{added["content"]}");
        Assert.True(interaction.IsResponseDeleted);
        Assert.NotEqual(NewKey, instance.AdminApiKey, StringComparer.Ordinal);
        Assert.Equal(NewKey, Crypto.Decrypt(instance.AdminApiKey));
        Assert.Equal(new Uri($"https://{FakeAzuraCast.Host}/"), new Uri(Crypto.Decrypt(instance.BaseUrl)));
        Assert.Equal((FakeServer.AdminRoleId, FakeServer.NotificationChannelId, FakeServer.GeneralChannelId), (instance.Preferences.InstanceAdminRoleId, instance.Preferences.NotificationChannelId, instance.Preferences.OutagesChannelId));
        Assert.Equal((true, false, true), (instance.Checks.ServerStatus, instance.Checks.Updates, instance.Checks.UpdatesShowChangelog));
    }

    [Fact]
    public async Task AMemberWithoutAdministratorIsRefusedAsync()
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["admin-role"] = StationAdminRole };

        JsonObject answer = await bot.RunAsync(CreateCall("modify-core", FakeServer.ServerId, options, FakeServer.ListenerId), TestContext.Current.CancellationToken);

        Assert.Equal(GeneralTextConstants.AdministratorRequired, $"{answer["content"]}");
    }

    [Theory]
    [InlineData("add-azuracast")]
    [InlineData("add-azuracast-station")]
    [InlineData("modify-azuracast")]
    [InlineData("modify-azuracast-station")]
    [InlineData("modify-core")]
    public async Task TheRoleOfEveryoneIsRefusedAsync(string command)
    {
        Dictionary<string, JsonNode> options = CreateOptionsWithRole(command, FakeServer.ToText(FakeServer.ServerId));

        JsonObject answer = await bot.RunAsync(CreateCall(command, FakeServer.ServerId, options), TestContext.Current.CancellationToken);

        Assert.Equal(GeneralTextConstants.ConfigRoleEveryone, $"{answer["content"]}");
    }

    [Fact]
    public async Task AStationIsStoredAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);

        FakeInteraction interaction = await bot.SendAsync(CreateCall("add-azuracast-station", serverId, CreateStationOptions(StationAdminRole)), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);
        AzuraCastStationEntity station = await ReadStationAsync(serverId, NewStationId, token);

        Assert.Equal(GeneralTextConstants.ConfigStationAdded, $"{answer["content"]}");
        Assert.True(interaction.IsResponseDeleted);
        Assert.NotEqual(StationKey, station.ApiKey, StringComparer.Ordinal);
        Assert.Equal(StationKey, Crypto.Decrypt(station.ApiKey));
        Assert.Equal((FakeServer.StationAdminRoleId, FakeServer.GeneralChannelId, "/Requests"), (station.Preferences.StationAdminRoleId, station.Preferences.RequestsChannelId, station.Preferences.FileUploadPath));
        Assert.Equal((0UL, 0UL), (station.Preferences.StationDjRoleId, station.Preferences.FileUploadChannelId));
        Assert.Equal((true, false), (station.Preferences.ShowPlaylistInNowPlaying, station.Checks.FileChanges));
    }

    [Fact]
    public async Task ANewAddressDeletesTheKeysOfTheStationsAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        AzuraCastStationUpdate stationUpdate = new() { ApiKey = StationKey };
        await bot.DbActions.UpdateAzuraCastStationAsync(serverId, BotFixture.UploadStationId, stationUpdate, token);
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["url"] = $"https://{FakeAzuraCast.OtherHost}/", ["api-key"] = NewKey };

        FakeInteraction interaction = await bot.SendAsync(CreateCall("modify-azuracast", serverId, options), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);
        AzuraCastEntity instance = await ReadInstanceAsync(serverId, token);

        Assert.Equal($"{GeneralTextConstants.ConfigInstanceModified}\n{GeneralTextConstants.ConfigInstanceNewAddressStationKeysDeleted}", $"{answer["content"]}");
        Assert.True(interaction.IsResponseDeleted);
        Assert.Equal(new Uri($"https://{FakeAzuraCast.OtherHost}/"), new Uri(Crypto.Decrypt(instance.BaseUrl)));
        Assert.Equal(NewKey, Crypto.Decrypt(instance.AdminApiKey));
        Assert.All(instance.Stations, static station => Assert.Empty(station.ApiKey));
    }

    [Theory]
    [InlineData($"https://{FakeAzuraCast.OtherHost}/", null, "also enter the administrator api key")]
    [InlineData("https://127.0.0.1/", NewKey, "The address of `127.0.0.1` is not public")]
    public async Task ARefusedAddressChangesNothingAsync(string address, string? key, string reason)
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        Dictionary<string, JsonNode> options = CreateAddressOptions(address, key);

        FakeInteraction interaction = await bot.SendAsync(CreateCall("modify-azuracast", serverId, options), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);
        AzuraCastEntity instance = await ReadInstanceAsync(serverId, token);

        Assert.Contains(reason, $"{answer["content"]}", StringComparison.Ordinal);
        Assert.True(interaction.IsResponseDeleted);
        Assert.Equal(new Uri($"https://{FakeAzuraCast.Host}/"), new Uri(Crypto.Decrypt(instance.BaseUrl)));
        Assert.Equal(FakeServer.NotificationChannelId, instance.Preferences.NotificationChannelId);
    }

    [Fact]
    public async Task OnlyTheNamedChecksOfAnInstanceChangeAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["server-status-while-offline"] = Disable, ["updates-changelog"] = Enable };

        JsonObject answer = await bot.RunAsync(CreateCall("modify-azuracast-checks", serverId, options), token);
        AzuraCastEntity instance = await ReadInstanceAsync(serverId, token);

        Assert.Equal(GeneralTextConstants.ConfigInstanceModifiedChecks, $"{answer["content"]}");
        Assert.Equal((false, false, true, false, true), (instance.Checks.ServerStatus, instance.Checks.ServerStatusWhileOffline, instance.Checks.ServerStatusOnCommand, instance.Checks.Updates, instance.Checks.UpdatesShowChangelog));
    }

    [Fact]
    public async Task OnlyTheNamedSettingsOfAStationChangeAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["station"] = BotFixture.UploadStationId, ["station-id"] = NewStationId, ["api-key"] = StationKey, ["show-playlist"] = Enable };
        Dictionary<string, JsonNode> checkOptions = new(StringComparer.Ordinal) { ["station"] = NewStationId, ["file-changes"] = Enable };

        FakeInteraction interaction = await bot.SendAsync(CreateCall("modify-azuracast-station", serverId, options), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);
        JsonObject checkAnswer = await bot.RunAsync(CreateCall("modify-azuracast-station-checks", serverId, checkOptions), token);
        AzuraCastStationEntity station = await ReadStationAsync(serverId, NewStationId, token);

        Assert.Equal(GeneralTextConstants.ConfigStationModified, $"{answer["content"]}");
        Assert.True(interaction.IsResponseDeleted);
        Assert.Equal(GeneralTextConstants.ConfigStationModifiedChecks, $"{checkAnswer["content"]}");
        Assert.Equal(StationKey, Crypto.Decrypt(station.ApiKey));
        Assert.Equal((FakeServer.StationAdminRoleId, FakeServer.UploadChannelId, BotFixture.UploadPath), (station.Preferences.StationAdminRoleId, station.Preferences.FileUploadChannelId, station.Preferences.FileUploadPath));
        Assert.Equal((true, true), (station.Preferences.ShowPlaylistInNowPlaying, station.Checks.FileChanges));
    }

    [Fact]
    public async Task AnAdminOfAStationMayNotChangeItsNumberAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["station"] = BotFixture.UploadStationId, ["station-id"] = NewStationId, ["show-playlist"] = Enable };

        JsonObject answer = await bot.RunAsync(CreateCall("modify-azuracast-station", serverId, options, FakeServer.StationAdminId), token);
        AzuraCastStationEntity station = await ReadStationAsync(serverId, BotFixture.UploadStationId, token);

        Assert.Equal($"You don't have the required permissions to execute this command!\nPlease contact <@&{AdminRole}>.", $"{answer["content"]}");
        Assert.False(station.Preferences.ShowPlaylistInNowPlaying);
    }

    [Fact]
    public async Task TheSettingsGoOnlyToTheMemberAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        await bot.DbActions.UpdateAzuraCastAsync(serverId, apiKey: NewKey, cancellationToken: token);

        JsonObject answer = await bot.RunAsync(CreateCall("get-settings", serverId), token);

        JsonObject settings = Assert.Single(bot.SentMessages, static message => message.ToJsonString().Contains(NewKey, StringComparison.Ordinal));
        Assert.Equal(GeneralTextConstants.ConfigGet, $"{answer["content"]}");
        Assert.Equal(FakeServer.ToText(FakeServer.OwnerId), $"{settings["channel_id"]}");
        Assert.Equal(["Settings Overview", "AzuraCast Settings", "AzuraCast Stations", "AzuraCast Stations"], settings["embeds"]!.AsArray().Select(static embed => $"{embed!["title"]}"), StringComparer.Ordinal);
    }

    [Fact]
    public async Task AStationAndThenItsInstanceAreDeletedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["station"] = BotFixture.UploadStationId };

        JsonObject stationAnswer = await bot.RunAsync(CreateCall("delete-azuracast-station", serverId, options), token);
        AzuraCastEntity instance = await ReadInstanceAsync(serverId, token);
        JsonObject instanceAnswer = await bot.RunAsync(CreateCall("delete-azuracast", serverId), token);

        Assert.Equal(GeneralTextConstants.ConfigStationDeleted, $"{stationAnswer["content"]}");
        Assert.Equal([BotFixture.ReadOnlyStationId], instance.Stations.Select(static station => station.StationId));
        Assert.Equal(GeneralTextConstants.ConfigInstanceDeleted, $"{instanceAnswer["content"]}");
        Assert.Null(await bot.DbActions.ReadAzuraCastAsync(serverId, cancellationToken: token));
        Assert.NotNull(await bot.DbActions.ReadGuildAsync(serverId, cancellationToken: token));
    }

    [Fact]
    public async Task TheSettingsAreResetAfterTheConfirmationAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        SlashCommandCall call = CreateCall("reset-settings", serverId);

        FakeInteraction interaction = await bot.SendAsync(call, token);
        AzuraCastEntity? beforeClick = await bot.DbActions.ReadAzuraCastAsync(serverId, cancellationToken: token);
        ButtonResult result = await bot.ClickAsync(call, interaction, [FakeServer.OwnerId], token);
        AzuraCastEntity? afterClick = await bot.DbActions.ReadAzuraCastAsync(serverId, cancellationToken: token);
        GuildEntity? guild = await bot.DbActions.ReadGuildAsync(serverId, cancellationToken: token);

        Assert.NotNull(beforeClick);
        Assert.Equal(GeneralTextConstants.ConfigReset, $"{result.Message["content"]}");
        Assert.Equal([FakeServer.OwnerId], result.AnsweredUserIds);
        Assert.Null(afterClick);
        Assert.False(guild?.LegalsAccepted);
    }

    [Fact]
    public async Task AnAddressThatIsNoWebsiteIsRefusedAsync()
    {
        Dictionary<string, JsonNode> options = CreateInstanceOptions(AdminRole);
        options["url"] = "ftp://azuracast.example";

        JsonObject answer = await bot.RunAsync(CreateCall("add-azuracast", FakeServer.ServerId, options), TestContext.Current.CancellationToken);

        Assert.Equal("The address in `url` is not valid. It has to start with `http://` or `https://`.", $"{answer["content"]}");
    }
}
