using System;

using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Settings.Validators;

using Microsoft.Extensions.Options;

using Xunit;

namespace AzzyBot.Bot.Tests.Settings.Validators;

public sealed class DiscordStatusSettingsValidatorTests
{
    private readonly DiscordStatusSettingsValidator _validator = new();

    private ValidateOptionsResult Validate(DiscordStatusSettings settings)
        => _validator.Validate(name: null, settings);

    private static void AssertFailsFor(string property, ValidateOptionsResult result)
    {
        Assert.True(result.Failed);
        Assert.Contains(property, Assert.Single(result.Failures), StringComparison.Ordinal);
    }

    [Fact]
    public void TheDefaultSettingsPass()
        => Assert.True(Validate(new()).Succeeded);

    [Theory]
    [InlineData(0)]
    [InlineData(5)]
    public void AnActivityAndAStatusInsideTheRangePass(int value)
    {
        DiscordStatusSettings settings = new() { Activity = value, Status = value };

        Assert.True(Validate(settings).Succeeded);
    }

    [Theory]
    [InlineData(-1)]
    [InlineData(6)]
    public void AnActivityOutsideTheRangeFails(int value)
    {
        DiscordStatusSettings settings = new() { Activity = value };

        AssertFailsFor(nameof(DiscordStatusSettings.Activity), Validate(settings));
    }

    [Theory]
    [InlineData(-1)]
    [InlineData(6)]
    public void AStatusOutsideTheRangeFails(int value)
    {
        DiscordStatusSettings settings = new() { Status = value };

        AssertFailsFor(nameof(DiscordStatusSettings.Status), Validate(settings));
    }

    [Theory]
    [InlineData("https://example.com/stream")]
    [InlineData("http://example.com")]
    public void AWebAddressForTheStreamPasses(string address)
    {
        DiscordStatusSettings settings = new() { StreamUrl = new(address) };

        Assert.True(Validate(settings).Succeeded);
    }

    [Fact]
    public void AStreamAddressWithAnotherSchemeFails()
    {
        DiscordStatusSettings settings = new() { StreamUrl = new("ssh://example.com/stream") };

        AssertFailsFor(nameof(DiscordStatusSettings.StreamUrl), Validate(settings));
    }
}
