using System;
using System.Text.Json.Nodes;
using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.IntegrationTests.Discord;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.CronJobs.AzuraCast;

public sealed class AzuraPersistentNowPlayingJobTests(BotFixture bot)
{
    /// <summary>
    /// A channel in which no other test reads, because the stand-in knows a channel with every number.
    /// </summary>
    private const ulong OpenChannelId = 3999;

    private static bool IsInChannel(JsonObject message, ulong channelId)
        => string.Equals($"{message["channel_id"]}", FakeServer.ToText(channelId), StringComparison.Ordinal);

    private async Task AddStationAsync(ulong serverId, ulong channelId, CancellationToken cancellationToken)
    {
        int station = await bot.AddStationAsync(serverId, apiKey: null, cancellationToken);
        await bot.DbActions.UpdateAzuraCastStationPreferencesAsync(serverId, station, nowPlayingEmbedChannelId: channelId, cancellationToken: cancellationToken);
    }

    [Fact]
    public async Task AStationThatFailsDoesNotStopTheNextOneAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithInstanceAsync(token);
        await AddStationAsync(serverId, FakeServer.ClosedChannelId, token);
        await AddStationAsync(serverId, OpenChannelId, token);

        bot.RunNowPlayingJob();
        JsonObject message = await bot.WaitForMessageAsync(static message => IsInChannel(message, OpenChannelId), token);
        JsonObject report = await bot.WaitForMessageAsync(static message => IsInChannel(message, FakeServer.ErrorChannelId) && $"{message["embeds"]}".Contains("UnauthorizedException", StringComparison.Ordinal), token);

        Assert.Equal("Now Playing", $"{message["embeds"]?[0]?["title"]}");
        Assert.Equal("UnauthorizedException", $"{report["embeds"]?[0]?["title"]}");
    }
}
