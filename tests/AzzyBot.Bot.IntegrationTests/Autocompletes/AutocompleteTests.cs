using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.IntegrationTests.AzuraCast;
using AzzyBot.Bot.IntegrationTests.Discord;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Autocompletes;

public sealed class AutocompleteTests(BotFixture bot)
{
    private static SlashCommandCall CreateCall(string name, string typedOption, string text, int? station = null, ulong userId = FakeServer.OwnerId, ulong serverId = FakeServer.ServerId)
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { [typedOption] = text };
        if (station is int number)
            options["station"] = number;

        return new() { Name = name, ServerId = serverId, UserId = userId, ChannelId = FakeServer.GeneralChannelId, Options = options, TypedOption = typedOption };
    }

    private static int[] ReadNumbers(IReadOnlyList<JsonNode> choices)
        => [.. choices.Select(static choice => (int)choice["value"]!)];

    [Theory]
    [InlineData(FakeServer.DjId, 2)]
    [InlineData(FakeServer.ListenerId, 0)]
    public async Task OnlyAMemberWhoMayRunTheCommandGetsStationsAsync(ulong userId, int expected)
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);

        IReadOnlyList<JsonNode> choices = await bot.SuggestAsync(CreateCall("dj skip-song", "station", "trial", userId: userId, serverId: serverId), token);

        Assert.Equal(expected, choices.Count);
    }

    [Fact]
    public async Task OnlyAStoppedStationIsOfferedForAStartAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        int stoppedStation = await bot.AddStationAsync(serverId, apiKey: null, token);
        bot.AzuraCast.ReadStation(stoppedStation)["is_enabled"] = false;

        IReadOnlyList<JsonNode> forStart = await bot.SuggestAsync(CreateCall("azuracast start-station", "station", string.Empty, serverId: serverId), token);
        IReadOnlyList<JsonNode> forStop = await bot.SuggestAsync(CreateCall("azuracast stop-station", "station", string.Empty, serverId: serverId), token);

        Assert.Equal([stoppedStation], ReadNumbers(forStart));
        Assert.Equal([BotFixture.UploadStationId, BotFixture.ReadOnlyStationId], ReadNumbers(forStop));
    }

    [Theory]
    [InlineData(true, "trial", true)]
    [InlineData(true, "another", false)]
    [InlineData(false, "trial", true)]
    public async Task SongsAreFoundWithAndWithoutTheRequestsOfTheStationAsync(bool hasRequests, string text, bool expected)
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);
        bot.AzuraCast.ReadStation(station)["enable_requests"] = hasRequests;

        IReadOnlyList<JsonNode> choices = await bot.SuggestAsync(CreateCall("music search-song", "song", text, station, FakeServer.ListenerId), token);

        Assert.Equal(expected, choices.Any(static choice => string.Equals((string?)choice["value"], AzuraCastData.SongId, StringComparison.Ordinal)));
    }

    [Fact]
    public async Task ASongWithAnUnusualNameIsOfferedWithTheOthersAsync()
    {
        IReadOnlyList<JsonNode> choices = await bot.SuggestAsync(CreateCall("music search-song", "song", string.Empty, BotFixture.UploadStationId), TestContext.Current.CancellationToken);

        Dictionary<string, string> names = choices.ToDictionary(static choice => $"{choice["value"]}", static choice => $"{choice["name"]}", StringComparer.Ordinal);
        Assert.Equal("Trial title - Trial artist", names[AzuraCastData.SongId]);
        Assert.Equal($"{string.Concat(Enumerable.Repeat("\U0001F3B5", 49))}…", names[AzuraCastData.LongSongId]);
        Assert.Equal(AzuraCastData.UntitledSongId, names[AzuraCastData.UntitledSongId]);
    }

    [Fact]
    public async Task APendingRequestIsOfferedByItsNumberAsync()
    {
        JsonNode choice = Assert.Single(await bot.SuggestAsync(CreateCall("dj delete-song-request", "request-id", "trial", BotFixture.UploadStationId), TestContext.Current.CancellationToken));

        Assert.Equal(AzuraCastData.PendingRequestId, (int)choice["value"]!);
    }

    [Fact]
    public async Task APlaylistIsOfferedWithItsStateAsync()
    {
        JsonNode choice = Assert.Single(await bot.SuggestAsync(CreateCall("dj switch-playlist", "playlist-id", "evening", BotFixture.UploadStationId), TestContext.Current.CancellationToken));

        Assert.Equal("Evening show (disabled)", $"{choice["name"]}");
        Assert.Equal(AzuraCastData.EveningPlaylistId, (int)choice["value"]!);
    }

    [Theory]
    [InlineData("azuracast get-system-logs", null)]
    [InlineData("azuracast get-station-logs", BotFixture.UploadStationId)]
    public async Task ALogIsOfferedUnderTheNameThatTheCommandTakesAsync(string command, int? station)
    {
        JsonNode choice = Assert.Single(await bot.SuggestAsync(CreateCall(command, "log-name", "trial", station), TestContext.Current.CancellationToken));

        Assert.Equal(AzuraCastData.LogName, (string?)choice["value"]);
    }
}
