using System;
using System.Collections.Generic;
using System.Text.Json.Nodes;
using System.Threading.Tasks;

using AzzyBot.Bot.IntegrationTests.Discord;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.General;

public sealed class CoreGroupTests(BotFixture bot)
{
    [Fact]
    public async Task PingIsAnsweredAsync()
    {
        SlashCommandCall call = new() { Name = "core stats ping", UserId = FakeServer.ListenerId, ChannelId = FakeServer.GeneralChannelId };

        JsonObject answer = await bot.RunAsync(call, TestContext.Current.CancellationToken);

        Assert.Matches("""^Pong! \d+ ms$""", $"{answer["content"]}");
    }

    [Theory]
    [InlineData("config modify-core", "This command is only for administrators.")]
    [InlineData("core unknown", "I don't have a command with this name. Use `/core help` without a command to see all of them.")]
    public async Task TheHelpSaysWhyItDoesNotShowACommandAsync(string command, string expected)
    {
        Dictionary<string, JsonNode> options = new(StringComparer.Ordinal) { ["command"] = command };
        SlashCommandCall call = new() { Name = "core help", UserId = FakeServer.ListenerId, ChannelId = FakeServer.GeneralChannelId, Options = options };

        JsonObject answer = await bot.RunAsync(call, TestContext.Current.CancellationToken);

        Assert.Equal(expected, $"{answer["content"]}");
    }
}
