using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.IntegrationTests.Discord;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.MusicStreaming;

public sealed class PlayerGroupTests(BotFixture bot)
{
    [Fact]
    public async Task AMissingPermissionOfTheBotIsNamedAsync()
    {
        SlashCommandCall call = new()
        {
            Name = "player join",
            UserId = FakeServer.ListenerId,
            ChannelId = FakeServer.GeneralChannelId,
            BotPermissions = new DiscordPermissions(DiscordPermission.Connect, DiscordPermission.ViewChannel)
        };

        JsonObject answer = await bot.RunAsync(call, TestContext.Current.CancellationToken);

        Assert.Equal("I don't have the required permissions to execute this command!\nI need these Discord permissions in this channel: Connect, Speak.", $"{answer["content"]}");
    }

    [Fact]
    public async Task AVoiceChannelThatTheBotMayNotJoinIsRefusedAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithVoiceAsync(token);
        SlashCommandCall call = new() { Name = "player join", ServerId = serverId, UserId = FakeServer.ListenerId, ChannelId = FakeServer.GeneralChannelId };

        JsonObject answer = await bot.RunAsync(call, token);

        Assert.Equal("I don't have permission to connect to the voice channel.", $"{answer["content"]}");
    }

    [Fact]
    public async Task AForumIsNotOfferedForTheNowPlayingEmbedAsync()
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["channel"] = FakeServer.ToText(FakeServer.ForumChannelId) };
        SlashCommandCall call = new() { Name = "player streaming-nowplaying-embed", UserId = FakeServer.OwnerId, ChannelId = FakeServer.GeneralChannelId, Options = options };

        await Assert.ThrowsAsync<ArgumentException>(async () => await bot.RunAsync(call, TestContext.Current.CancellationToken));
    }
}
