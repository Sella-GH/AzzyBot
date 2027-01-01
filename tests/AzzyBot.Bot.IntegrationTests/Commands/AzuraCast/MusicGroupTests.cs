using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;
using System.Threading.Tasks;

using AzzyBot.Bot.IntegrationTests.AzuraCast;
using AzzyBot.Bot.IntegrationTests.Discord;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.AzuraCast;

public sealed class MusicGroupTests(BotFixture bot)
{
    private static SlashCommandCall CreateUpload(FakeAttachment file, int station = BotFixture.UploadStationId, ulong channelId = FakeServer.UploadChannelId, ulong userId = FakeServer.ListenerId)
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["station"] = station };

        return new() { Name = "music upload-files", UserId = userId, ChannelId = channelId, Options = options, Attachment = file };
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
}
