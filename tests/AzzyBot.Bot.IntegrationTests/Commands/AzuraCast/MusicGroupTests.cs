using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.IntegrationTests.AzuraCast;
using AzzyBot.Bot.IntegrationTests.Discord;
using AzzyBot.Core.Constants;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.AzuraCast;

public sealed class MusicGroupTests(BotFixture bot)
{
    private static SlashCommandCall CreateUpload(FakeAttachment file, int station = BotFixture.UploadStationId, ulong channelId = FakeServer.UploadChannelId, ulong userId = FakeServer.ListenerId)
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["station"] = station };

        return new() { Name = "music upload-files", UserId = userId, ChannelId = channelId, Options = options, Attachment = file };
    }

    private static SlashCommandCall CreateCall(string name, int station, string? option = null, JsonNode? value = null, ulong channelId = FakeServer.GeneralChannelId)
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["station"] = station };
        if (option is not null && value is not null)
            options[option] = value;

        return new() { Name = $"music {name}", UserId = FakeServer.ListenerId, ChannelId = channelId, Options = options };
    }

    [Fact]
    public async Task AFileWithTagsIsUploadedAsync()
    {
        FakeAttachment file = new("accepted.mp3", FakeSong.Create("Trial title", "Trial artist"));

        JsonObject answer = await bot.RunAsync(CreateUpload(file), TestContext.Current.CancellationToken);

        Assert.Equal("File Uploaded", $"{answer["embeds"]?[0]?["title"]}");
        Assert.Equal(AzuraCastData.StationName, $"{answer["embeds"]?[0]?["fields"]?[0]?["value"]}");
        Assert.Equal(file.Content.ToArray(), Assert.Contains($"{BotFixture.UploadPath}/accepted.mp3", bot.AzuraCast.Uploads));
    }

    [Fact]
    public async Task AFileWithoutArtistIsRefusedAsync()
    {
        FakeAttachment file = new("refused.mp3", FakeSong.Create("Trial title", artist: null));

        JsonObject answer = await bot.RunAsync(CreateUpload(file), TestContext.Current.CancellationToken);

        Assert.Contains("The performers tag is missing.", $"{answer["content"]}", StringComparison.Ordinal);
        Assert.DoesNotContain(bot.AzuraCast.Uploads.Keys, static path => path.EndsWith("refused.mp3", StringComparison.Ordinal));
    }

    [Fact]
    public async Task AnotherChannelIsRefusedAsync()
    {
        FakeAttachment file = new("channel.mp3", FakeSong.Create("Trial title", "Trial artist"));

        JsonObject answer = await bot.RunAsync(CreateUpload(file, channelId: FakeServer.GeneralChannelId), TestContext.Current.CancellationToken);

        Assert.Contains($"<#{FakeServer.ToText(FakeServer.UploadChannelId)}>", $"{answer["content"]}", StringComparison.Ordinal);
    }

    [Fact]
    public async Task AMemberWhoMayNotAttachFilesIsRefusedAsync()
    {
        FakeAttachment file = new("permission.mp3", FakeSong.Create("Trial title", "Trial artist"));

        JsonObject answer = await bot.RunAsync(CreateUpload(file, userId: FakeServer.MutedListenerId), TestContext.Current.CancellationToken);

        Assert.Equal("You don't have the required permissions to execute this command!\nYou need the Discord permission Attach Files in this channel.", $"{answer["content"]}");
        Assert.DoesNotContain(bot.AzuraCast.Uploads.Keys, static path => path.EndsWith("permission.mp3", StringComparison.Ordinal));
    }

    [Fact]
    public async Task AStationWithoutUploadsIsRefusedAsync()
    {
        FakeAttachment file = new("feature.mp3", FakeSong.Create("Trial title", "Trial artist"));

        JsonObject answer = await bot.RunAsync(CreateUpload(file, BotFixture.ReadOnlyStationId), TestContext.Current.CancellationToken);

        Assert.Contains($"<@&{FakeServer.ToText(FakeServer.StationAdminRoleId)}>", $"{answer["content"]}", StringComparison.Ordinal);
    }

    [Fact]
    public async Task TheHistoryOfADayIsSentAsAFileAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;

        FakeInteraction interaction = await bot.SendAsync(CreateCall("get-song-history", BotFixture.UploadStationId, "date", "03/04/2026"), token);
        await interaction.WaitForAnswerAsync(token);

        KeyValuePair<string, byte[]> file = Assert.Single(interaction.Files);
        string text = Encoding.UTF8.GetString(file.Value);
        Assert.EndsWith(".csv", file.Key, StringComparison.Ordinal);
        Assert.Contains(AzuraCastData.HistoryDay, text, StringComparison.Ordinal);
        Assert.Contains("Trial title", text, StringComparison.Ordinal);
    }

    [Fact]
    public async Task ADateInAnotherOrderIsRefusedAsync()
    {
        JsonObject answer = await bot.RunAsync(CreateCall("get-song-history", BotFixture.UploadStationId, "date", "04/31/2026"), TestContext.Current.CancellationToken);

        Assert.Equal(GeneralTextConstants.DateFormatInvalid, $"{answer["content"]}");
    }

    [Fact]
    public async Task TheSongsOfAPlaylistAreSentAsAFileAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;

        FakeInteraction interaction = await bot.SendAsync(CreateCall("get-songs-in-playlist", BotFixture.UploadStationId, "playlist-id", AzuraCastData.MorningPlaylistId), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);

        KeyValuePair<string, byte[]> file = Assert.Single(interaction.Files);
        Assert.Equal("Here are the songs in playlist **Morning show**.", $"{answer["content"]}");
        Assert.EndsWith("_PlaylistSongs_morning_show.csv", file.Key, StringComparison.Ordinal);
        Assert.Contains("Trial title", Encoding.UTF8.GetString(file.Value), StringComparison.Ordinal);
    }

    [Fact]
    public async Task AnUnknownPlaylistIsRefusedAsync()
    {
        JsonObject answer = await bot.RunAsync(CreateCall("get-songs-in-playlist", BotFixture.UploadStationId, "playlist-id", 99), TestContext.Current.CancellationToken);

        Assert.Equal(GeneralTextConstants.PlaylistNotFound, $"{answer["content"]}");
    }

    [Fact]
    public async Task ThePictureOfAPrivateStationIsSentAsAFileAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);
        bot.AzuraCast.ReadStation(station)["is_public"] = false;

        FakeInteraction interaction = await bot.SendAsync(CreateCall("now-playing", station), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);

        KeyValuePair<string, byte[]> file = Assert.Single(interaction.Files);
        Assert.Equal(AzuraCastData.Picture, file.Value);
        Assert.Equal("Now Playing", $"{answer["embeds"]?[0]?["title"]}");
        Assert.Equal($"attachment://{file.Key}", $"{answer["embeds"]?[0]?["thumbnail"]?["url"]}");
    }

    [Fact]
    public async Task ASongIsOfferedForARequestAsync()
    {
        JsonObject answer = await bot.RunAsync(CreateCall("search-song", BotFixture.UploadStationId, "song", AzuraCastData.SongId), TestContext.Current.CancellationToken);

        Assert.Equal("Song Search", $"{answer["embeds"]?[0]?["title"]}");
        Assert.Equal("Request Song", $"{answer["components"]?[0]?["components"]?[0]?["label"]}");
    }

    [Fact]
    public async Task OnlyTheMemberWhoSearchedRequestsTheSongAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);
        SlashCommandCall call = CreateCall("search-song", station, "song", AzuraCastData.SongId);

        FakeInteraction interaction = await bot.SendAsync(call, token);
        ButtonResult result = await bot.ClickAsync(call, interaction, [FakeServer.OwnerId, FakeServer.ListenerId], token);
        await bot.AzuraCast.WaitForChangeAsync($"/api/station/{station.ToString(CultureInfo.InvariantCulture)}/request/request-{AzuraCastData.SongId}", token);

        Assert.Equal([FakeServer.ListenerId], result.AnsweredUserIds);
        Assert.Empty(result.Message["components"]?.AsArray() ?? []);
    }

    [Fact]
    public async Task AQueuedSongIsNotOfferedAgainAsync()
    {
        JsonObject answer = await bot.RunAsync(CreateCall("search-song", BotFixture.UploadStationId, "song", AzuraCastData.QueuedSongId), TestContext.Current.CancellationToken);

        Assert.StartsWith("This song is already queued", $"{answer["embeds"]?[0]?["footer"]?["text"]}", StringComparison.Ordinal);
        Assert.Empty(answer["components"]?.AsArray() ?? []);
    }

    [Fact]
    public async Task ASearchInAnotherChannelIsRefusedAsync()
    {
        SlashCommandCall call = CreateCall("search-song", BotFixture.UploadStationId, "song", AzuraCastData.SongId, FakeServer.UploadChannelId);

        JsonObject answer = await bot.RunAsync(call, TestContext.Current.CancellationToken);

        Assert.Contains($"<#{FakeServer.ToText(FakeServer.GeneralChannelId)}>", $"{answer["content"]}", StringComparison.Ordinal);
    }

    [Fact]
    public async Task AnArtworkOverTheLimitOfDiscordIsLeftOutAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        int station = await bot.AddStationAsync(apiKey: null, token);
        bot.AzuraCast.ReadStation(station)["is_public"] = false;
        bot.AzuraCast.SetPicture(station, new byte[FileSizeConstants.DiscordFileSize + 1]);

        FakeInteraction interaction = await bot.SendAsync(CreateCall("now-playing", station), token);
        JsonObject answer = await interaction.WaitForAnswerAsync(token);

        Assert.Empty(interaction.Files);
        Assert.Equal("Now Playing", $"{answer["embeds"]?[0]?["title"]}");
        Assert.Null(answer["embeds"]?[0]?["thumbnail"]);
        Assert.Equal("The artwork is too big for Discord, so I left it out.", $"{answer["content"]}");
    }
}
