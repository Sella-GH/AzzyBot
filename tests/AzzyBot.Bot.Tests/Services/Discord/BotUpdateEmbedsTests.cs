using System;

using AzzyBot.Bot.Services.Discord;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.Discord;

public sealed class BotUpdateEmbedsTests
{
    [Theory]
    [InlineData(4096, false)]
    [InlineData(4097, true)]
    public void AChangelogThatIsTooLongBecomesALink(int length, bool isLink)
    {
        Uri url = new("https://example.com/changelog");

        DiscordEmbed embed = BotUpdateEmbeds.BuildAzzyUpdatesChangelogEmbed(new(c: 'a', count: length), url);

        Assert.Equal(isLink, embed.Description?.Contains(url.AbsoluteUri, StringComparison.Ordinal));
    }
}
