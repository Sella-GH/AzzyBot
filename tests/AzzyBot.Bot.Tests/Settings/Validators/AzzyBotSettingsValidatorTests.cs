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
    [InlineData("azuracast.lan", true)]
    [InlineData("azuracast.lan.", true)]
    [InlineData("192.168.1.10", true)]
    [InlineData("fd00::1", true)]
    [InlineData("http://azuracast.lan", false)]
    [InlineData("azuracast.lan:8080", false)]
    [InlineData("azuracast.lan/radio", false)]
    [InlineData("192.168.1.0/24", false)]
    [InlineData("", false)]
    public void AnAllowedPrivateHostIsOneNameOrOneAddress(string host, bool expected)
    {
        AzzyBotSettings settings = Create("token");
        settings.AllowedPrivateHosts = [host];

        Assert.Equal(expected, Validate(settings).Succeeded);
    }

    [Theory]
    [InlineData(0, 2, 3, nameof(AzzyBotSettings.ServerId))]
    [InlineData(1, 0, 3, nameof(AzzyBotSettings.ErrorChannelId))]
    [InlineData(1, 2, 0, nameof(AzzyBotSettings.NotificationChannelId))]
    public void AnIdOfZeroFails(ulong serverId, ulong errorChannelId, ulong notificationChannelId, string setting)
    {
        AzzyBotSettings settings = Create("token") with { ServerId = serverId, ErrorChannelId = errorChannelId, NotificationChannelId = notificationChannelId };

        ValidateOptionsResult result = Validate(settings);

        Assert.True(result.Failed);
        Assert.Matches($"The {setting} has to be .+ and cannot be 0", Assert.Single(result.Failures));
    }

    [Fact]
    public void ABlankTokenFails()
    {
        ValidateOptionsResult result = Validate(Create("   "));

        Assert.True(result.Failed);
        Assert.Contains(nameof(AzzyBotSettings.BotToken), Assert.Single(result.Failures), StringComparison.Ordinal);
    }
}
