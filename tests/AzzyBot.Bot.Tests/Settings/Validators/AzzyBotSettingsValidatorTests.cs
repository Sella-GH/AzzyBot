using System;

using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Settings.Validators;

using Microsoft.Extensions.Options;

using Xunit;

namespace AzzyBot.Bot.Tests.Settings.Validators;

public sealed class AzzyBotSettingsValidatorTests
{
    private readonly AzzyBotSettingsValidator _validator = new();

    private static AzzyBotSettings Create(string token)
        => new()
        {
            BotToken = token,
            ServerId = 1,
            ErrorChannelId = 2,
            NotificationChannelId = 3
        };

    private ValidateOptionsResult Validate(AzzyBotSettings settings)
        => _validator.Validate(name: null, settings);

    [Fact]
    public void SettingsWithATokenPass()
        => Assert.True(Validate(Create("token")).Succeeded);

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public void AMissingTokenFails(string token)
    {
        ValidateOptionsResult result = Validate(Create(token));

        Assert.True(result.Failed);
        Assert.Contains(nameof(AzzyBotSettings.BotToken), Assert.Single(result.Failures), StringComparison.Ordinal);
    }
}
