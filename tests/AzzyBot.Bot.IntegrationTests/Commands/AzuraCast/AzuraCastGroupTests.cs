using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.IntegrationTests.AzuraCast;
using AzzyBot.Bot.IntegrationTests.Discord;
using AzzyBot.Data.Entities;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.AzuraCast;

public sealed class AzuraCastGroupTests(BotFixture bot)
{
    private static SlashCommandCall CreateCall(string name, Dictionary<string, JsonNode> options, ulong userId = FakeServer.StationAdminId, ulong serverId = FakeServer.ServerId)
        => new() { Name = $"azuracast {name}", ServerId = serverId, UserId = userId, ChannelId = FakeServer.GeneralChannelId, Options = options };

    private static Dictionary<string, JsonNode> CreateStationOptions(int station)
        => new(StringComparer.Ordinal) { ["station"] = station };

    private static Dictionary<string, JsonNode> CreateLogOptions(string command, string logName)
        => (string.Equals(command, "get-station-logs", StringComparison.Ordinal))
            ? new(StringComparer.Ordinal) { ["station"] = BotFixture.UploadStationId, ["log-name"] = logName }
            : new(StringComparer.Ordinal) { ["log-name"] = logName };

    private static async Task<Dictionary<string, string>> ReadArchiveAsync(byte[] content, CancellationToken cancellationToken)
    {
        Dictionary<string, string> files = [with(StringComparer.Ordinal)];
        await using MemoryStream stream = new(content);
        await using ZipArchive archive = new(stream, ZipArchiveMode.Read);
        foreach (ZipArchiveEntry entry in archive.Entries)
        {
            await using Stream entryStream = await entry.OpenAsync(cancellationToken);
            using StreamReader reader = new(entryStream, Encoding.UTF8);
            files[entry.Name] = await reader.ReadToEndAsync(cancellationToken);
        }

        return files;
    }

    private static bool IsNotice(JsonObject message, int station)
        => string.Equals($"{message["channel_id"]}", FakeServer.ToText(FakeServer.NotificationChannelId), StringComparison.Ordinal)
            && $"{message["content"]}".Contains($"endpoint on station {station.ToString(CultureInfo.InvariantCulture)}.", StringComparison.Ordinal);

    [Fact]
    public async Task AllPlaylistsAreExportedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        Dictionary<string, JsonNode> options = CreateStationOptions(BotFixture.UploadStationId);
        options["format"] = "m3u";

        FakeInteraction interaction = await bot.SendAsync(CreateCall("export-playlists", options), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);

        KeyValuePair<string, byte[]> file = Assert.Single(interaction.Files);
        Dictionary<string, string> playlists = await ReadArchiveAsync(file.Value, token);
        Assert.Equal($"Here are the playlists from station **{AzuraCastData.StationName}**", $"{answer["content"]}");
        Assert.EndsWith(".zip", file.Key, StringComparison.Ordinal);
        Assert.Equal(2, playlists.Count);
        Assert.Equal(AzuraCastData.CreateExport("11", "m3u"), playlists.Single(static playlist => playlist.Key.EndsWith("-11-morning_show.m3u", StringComparison.Ordinal)).Value);
    }

    [Fact]
    public async Task AnUnknownPlaylistIsNotExportedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        Dictionary<string, JsonNode> options = CreateStationOptions(BotFixture.UploadStationId);
        options["format"] = "pls";
        options["user-playlist"] = 99;

        FakeInteraction interaction = await bot.SendAsync(CreateCall("export-playlists", options), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);

        Assert.Equal(GeneralTextConstants.PlaylistNotFound, $"{answer["content"]}");
        Assert.Empty(interaction.Files);
    }

    [Theory]
    [InlineData("get-system-logs")]
    [InlineData("get-station-logs")]
    public async Task ALogIsSentAsAFileAsync(string command)
    {
        CancellationToken token = TestContext.Current.CancellationToken;

        FakeInteraction interaction = await bot.SendAsync(CreateCall(command, CreateLogOptions(command, AzuraCastData.LogName), FakeServer.OwnerId), token);
        await interaction.WaitForAnswerAsync(token);

        KeyValuePair<string, byte[]> file = Assert.Single(interaction.Files);
        Assert.EndsWith(".log", file.Key, StringComparison.Ordinal);
        Assert.Equal($"The lines of {AzuraCastData.LogName}", Encoding.UTF8.GetString(file.Value).Trim());
    }

    [Theory]
    [InlineData("get-system-logs")]
    [InlineData("get-station-logs")]
    public async Task AnUnknownLogIsRefusedAsync(string command)
    {
        JsonObject answer = await bot.RunAsync(CreateCall(command, CreateLogOptions(command, "another_log"), FakeServer.OwnerId), TestContext.Current.CancellationToken);

        Assert.Equal(GeneralTextConstants.LogNotFound, $"{answer["content"]}");
    }

    [Fact]
    public async Task AnAdminOfAStationMayNotReadTheSystemLogsAsync()
    {
        JsonObject answer = await bot.RunAsync(CreateCall("get-system-logs", CreateLogOptions("get-system-logs", AzuraCastData.LogName)), TestContext.Current.CancellationToken);

        Assert.Equal($"You don't have the required permissions to execute this command!\nPlease contact <@&{FakeServer.ToText(FakeServer.AdminRoleId)}>.", $"{answer["content"]}");
    }

    [Fact]
    public async Task ARefusedKeyIsReportedToTheServerAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(FakeAzuraCast.RefusedKey, token);

        JsonObject answer = await bot.RunAsync(CreateCall("toggle-song-requests", CreateStationOptions(station)), token);

        Assert.Equal(GeneralTextConstants.PermissionIssue, $"{answer["content"]}");
        await bot.WaitForMessageAsync(message => IsNotice(message, station), token);
        Assert.True((bool)bot.AzuraCast.ReadStation(station)["enable_requests"]!);
    }

    [Fact]
    public async Task AStationIsStoppedAndStartedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);

        JsonObject stopAnswer = await bot.RunAsync(CreateCall("stop-station", CreateStationOptions(station)), token);
        bool isEnabledAfterStop = (bool)bot.AzuraCast.ReadStation(station)["is_enabled"]!;
        JsonObject startAnswer = await bot.RunAsync(CreateCall("start-station", CreateStationOptions(station)), token);
        bool isEnabledAfterStart = (bool)bot.AzuraCast.ReadStation(station)["is_enabled"]!;

        Assert.Equal($"I stopped the station **{AzuraCastData.StationName}**.", $"{stopAnswer["content"]}");
        Assert.False(isEnabledAfterStop);
        Assert.Equal("I activated the station, please wait for it to start up.", $"{startAnswer["content"]}");
        Assert.True(isEnabledAfterStart);
    }

    [Fact]
    public async Task SongRequestsAreToggledAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);

        JsonObject answer = await bot.RunAsync(CreateCall("toggle-song-requests", CreateStationOptions(station)), token);

        Assert.Equal($"I disabled song requests for station **{AzuraCastData.StationName}**.", $"{answer["content"]}");
        Assert.False((bool)bot.AzuraCast.ReadStation(station)["enable_requests"]!);
    }

    [Fact]
    public async Task TheNowPlayingEmbedIsSetAndRemovedAsync()
    {
        const ulong MessageId = 7001;
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);
        Dictionary<string, JsonNode> options = CreateStationOptions(station);
        options["channel"] = FakeServer.ToText(FakeServer.GeneralChannelId);

        await bot.RunAsync(CreateCall("station-nowplaying-embed", options), token);
        AzuraCastStationPreferencesEntity? afterSet = await bot.DbActions.ReadAzuraCastStationPreferencesAsync(FakeServer.ServerId, station, cancellationToken: token);
        await bot.DbActions.UpdateAzuraCastStationPreferencesAsync(FakeServer.ServerId, station, nowPlayingEmbedMessageId: MessageId, cancellationToken: token);
        JsonObject answer = await bot.RunAsync(CreateCall("station-nowplaying-embed", CreateStationOptions(station)), token);
        AzuraCastStationPreferencesEntity? afterRemoval = await bot.DbActions.ReadAzuraCastStationPreferencesAsync(FakeServer.ServerId, station, cancellationToken: token);

        Assert.Equal(FakeServer.GeneralChannelId, afterSet?.NowPlayingEmbedChannelId);
        Assert.StartsWith("I removed the now playing embed message", $"{answer["content"]}", StringComparison.Ordinal);
        Assert.Contains(MessageId.ToString(CultureInfo.InvariantCulture), bot.DeletedMessages, StringComparer.Ordinal);
        Assert.Equal((0UL, 0UL), (afterRemoval?.NowPlayingEmbedChannelId, afterRemoval?.NowPlayingEmbedMessageId));
    }

    [Fact]
    public async Task AnInstanceWithoutANewVersionIsNotUpdatedAsync()
    {
        JsonObject answer = await bot.RunAsync(CreateCall("update-instance", [with(StringComparer.Ordinal)], FakeServer.OwnerId), TestContext.Current.CancellationToken);

        Assert.Equal(GeneralTextConstants.InstanceUpToDate, $"{answer["content"]}");
    }

    [Fact]
    public async Task AnInstanceWithANewVersionIsUpdatedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        await bot.DbActions.UpdateAzuraCastAsync(serverId, new($"https://{FakeAzuraCast.OtherHost}/"), "no-real-key", isOnline: true, token);

        JsonObject answer = await bot.RunAsync(CreateCall("update-instance", [with(StringComparer.Ordinal)], FakeServer.OwnerId, serverId), token);

        Assert.StartsWith("I initiated the update", $"{answer["content"]}", StringComparison.Ordinal);
        await bot.AzuraCast.Update.WaitAsync(TimeSpan.FromSeconds(15), TimeProvider.System, token);
    }

    [Theory]
    [InlineData("get-system-logs")]
    [InlineData("get-station-logs")]
    public async Task ALogOverTheLimitOfDiscordIsNotSentAsync(string command)
    {
        CancellationToken token = TestContext.Current.CancellationToken;

        FakeInteraction interaction = await bot.SendAsync(CreateCall(command, CreateLogOptions(command, AzuraCastData.LargeLogName), FakeServer.OwnerId), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);

        Assert.Equal("This file is too big for Discord, so I can't send it.", $"{answer["content"]}");
        Assert.Empty(interaction.Files);
    }

    [Fact]
    public async Task AForumIsNotOfferedForTheNowPlayingEmbedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);
        Dictionary<string, JsonNode> options = CreateStationOptions(station);
        options["channel"] = FakeServer.ToText(FakeServer.ForumChannelId);

        await Assert.ThrowsAsync<ArgumentException>(async () => await bot.RunAsync(CreateCall("station-nowplaying-embed", options), token));
    }
}
