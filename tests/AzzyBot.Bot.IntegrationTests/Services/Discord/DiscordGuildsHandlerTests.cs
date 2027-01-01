using System;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.IntegrationTests.Discord;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Services.Discord;

public sealed class DiscordGuildsHandlerTests(BotFixture bot)
{
    private static bool IsInChannel(JsonObject message, ulong channelId)
        => string.Equals($"{message["channel_id"]}", FakeServer.ToText(channelId), StringComparison.Ordinal);

    [Fact]
    public async Task AnOwnerWithoutDirectMessagesDoesNotStopTheNoticeAboutTheServerAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;

        string serverId = FakeServer.ToText(await bot.AddServerWithClosedOwnerAsync(token));

        JsonObject notice = await bot.WaitForMessageAsync(message => IsInChannel(message, FakeServer.NotificationChannelId) && $"{message["embeds"]}".Contains(serverId, StringComparison.Ordinal), token);
        JsonObject report = await bot.WaitForMessageAsync(static message => IsInChannel(message, FakeServer.ErrorChannelId) && $"{message["embeds"]}".Contains("UnauthorizedException", StringComparison.Ordinal), token);

        Assert.Contains(serverId, $"{notice["embeds"]}", StringComparison.Ordinal);
        Assert.NotNull(report["embeds"]);
    }
}
