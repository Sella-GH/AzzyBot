using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.IntegrationTests.AzuraCast;
using AzzyBot.Bot.IntegrationTests.Discord;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.AzuraCast;

public sealed class DjGroupTests(BotFixture bot)
{
    private static SlashCommandCall CreateCall(string name, int station, string? option = null, JsonNode? value = null, ulong userId = FakeServer.DjId)
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["station"] = station };
        if (option is not null && value is not null)
            options[option] = value;

        return new() { Name = $"dj {name}", UserId = userId, ChannelId = FakeServer.GeneralChannelId, Options = options };
    }

    private IReadOnlyList<string> ReadChanges(int station)
    {
        string path = string.Create(CultureInfo.InvariantCulture, $"/api/station/{station}/");

        return [.. bot.AzuraCast.Changes.Where(change => change.Path.StartsWith(path, StringComparison.Ordinal)).Select(change => $"{change.Method} {change.Path[path.Length..]}")];
    }

    [Fact]
    public async Task AMemberWithoutTheRoleIsRefusedAsync()
    {
        SlashCommandCall call = CreateCall("add-internal-song-request", BotFixture.UploadStationId, "song", AzuraCastData.SongId, FakeServer.ListenerId);

        JsonObject answer = await bot.RunAsync(call, TestContext.Current.CancellationToken);

        Assert.Equal($"You don't have the required permissions to execute this command!\nPlease contact <@&{FakeServer.ToText(FakeServer.DjRoleId)}>.", $"{answer["content"]}");
    }

    [Fact]
    public async Task AnInternalRequestIsSentAndCountedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);

        JsonObject answer = await bot.RunAsync(CreateCall("add-internal-song-request", station, "song", AzuraCastData.SongId), token);
        int requests = await bot.DbActions.ReadAzuraCastStationRequestsCountAsync(FakeServer.ServerId, station, token);

        AzuraCastChange change = Assert.Single(bot.AzuraCast.Changes, change => change.Path.EndsWith($"/{station.ToString(CultureInfo.InvariantCulture)}/files/batch", StringComparison.Ordinal));
        Assert.StartsWith("You're sneaky!", $"{answer["content"]}", StringComparison.Ordinal);
        Assert.Equal(AzuraCastData.SongPath, $"{JsonNode.Parse(change.Body)?["files"]?[0]}");
        Assert.Equal(1, requests);
    }

    [Fact]
    public async Task AnUnknownSongIsNotRequestedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);

        JsonObject answer = await bot.RunAsync(CreateCall("add-internal-song-request", station, "song", "unknown"), token);

        Assert.Equal(GeneralTextConstants.SongRequestNotFound, $"{answer["content"]}");
        Assert.Empty(ReadChanges(station));
    }

    [Theory]
    [InlineData(0, "POST reports/requests/clear")]
    [InlineData(5, "DELETE reports/requests/5")]
    public async Task OneRequestOrAllOfThemAreDeletedAsync(int requestId, string expected)
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);

        await bot.RunAsync(CreateCall("delete-song-request", station, "request-id", requestId), token);

        Assert.Equal([expected], ReadChanges(station), StringComparer.Ordinal);
    }

    [Fact]
    public async Task ASecondSkipRightAfterTheFirstIsRefusedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);

        JsonObject first = await bot.RunAsync(CreateCall("skip-song", station), token);
        JsonObject second = await bot.RunAsync(CreateCall("skip-song", station), token);

        Assert.Equal("I skipped **Trial title** by **Trial artist**.", $"{first["content"]}");
        Assert.Equal(GeneralTextConstants.SkipToFast, $"{second["content"]}");
        Assert.Equal(["POST backend/skip"], ReadChanges(station), StringComparer.Ordinal);
    }

    [Fact]
    public async Task APlaylistIsSwitchedOnAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);

        JsonObject answer = await bot.RunAsync(CreateCall("switch-playlist", station, "playlist-id", AzuraCastData.EveningPlaylistId), token);

        Assert.Contains("**Evening show** is now **enabled**.", $"{answer["content"]}", StringComparison.Ordinal);
        Assert.Equal(["PUT playlist/12/toggle"], ReadChanges(station), StringComparer.Ordinal);
    }

    [Fact]
    public async Task AnUnknownPlaylistChangesNothingAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);

        JsonObject answer = await bot.RunAsync(CreateCall("switch-playlist", station, "playlist-id", 99), token);

        Assert.Equal(GeneralTextConstants.PlaylistNotFound, $"{answer["content"]}");
        Assert.Empty(ReadChanges(station));
    }
}
