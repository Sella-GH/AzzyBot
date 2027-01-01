using System;

using AzzyBot.Bot.Models.Discord;
using AzzyBot.Bot.Services.Discord;

using DSharpPlus.Entities;

using Xunit;

namespace AzzyBot.Bot.Tests.Services.Discord;

public sealed class ErrorReportEmbedTests
{
    [Fact]
    public void AnErrorBeforeTheFirstConnectionIsReportedWithoutThePictureOfTheBot()
    {
        InvalidOperationException exception = new("Discord refused the list of servers.");
        AzzyExceptionEmbed values = new() { Exception = exception, Timestamp = "01/01/2027 12:00:00" };

        DiscordEmbed embed = ErrorReportEmbed.BuildAzzyExceptionEmbed(values, bot: null);

        Assert.Equal(nameof(InvalidOperationException), embed.Title);
        Assert.Equal(exception.Message, embed.Description);
        Assert.Null(embed.Author?.IconUrl);
    }
}
