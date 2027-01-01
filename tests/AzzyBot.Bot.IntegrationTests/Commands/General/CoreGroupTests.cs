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
}
