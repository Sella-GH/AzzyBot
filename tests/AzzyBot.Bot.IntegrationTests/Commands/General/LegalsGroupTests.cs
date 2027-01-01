using System.Threading;
using System.Threading.Tasks;

using AzzyBot.Bot.Constants;
using AzzyBot.Bot.IntegrationTests.Discord;
using AzzyBot.Data.Entities;

using Xunit;

namespace AzzyBot.Bot.IntegrationTests.Commands.General;

public sealed class LegalsGroupTests(BotFixture bot)
{
    [Fact]
    public async Task TheLegalTermsAreAcceptedWithTheButtonAsync()
    {
        CancellationToken token = TestContext.Current.CancellationToken;
        ulong serverId = await bot.AddServerWithoutLegalTermsAsync(token);
        SlashCommandCall call = new() { Name = "legals accept-legals", ServerId = serverId, UserId = FakeServer.OwnerId, ChannelId = FakeServer.GeneralChannelId };

        FakeInteraction interaction = await bot.SendAsync(call, token);
        GuildEntity? beforeClick = await bot.DbActions.ReadGuildAsync(serverId, cancellationToken: token);
        ButtonResult result = await bot.ClickAsync(call, interaction, [FakeServer.OwnerId], token);
        GuildEntity? afterClick = await bot.DbActions.ReadGuildAsync(serverId, cancellationToken: token);

        Assert.False(beforeClick?.LegalsAccepted);
        Assert.Equal(GeneralTextConstants.LegalsAccepted, $"{result.Message["content"]}");
        Assert.Equal([FakeServer.OwnerId], result.AnsweredUserIds);
        Assert.True(afterClick?.LegalsAccepted);
    }
}
