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

    [Theory]
    [InlineData(0)]
    [InlineData(5)]
    public void AnActivityAndAStatusInsideTheRangePass(int value)
    {
        DiscordStatusSettings settings = new() { Activity = value, Status = value };

        Assert.True(Validate(settings).Succeeded);
    }

    [Theory]
    [InlineData(-1, 0, nameof(DiscordStatusSettings.Activity))]
    [InlineData(6, 0, nameof(DiscordStatusSettings.Activity))]
    [InlineData(0, -1, nameof(DiscordStatusSettings.Status))]
    [InlineData(0, 6, nameof(DiscordStatusSettings.Status))]
    public void AnActivityOrAStatusOutsideTheRangeFails(int activity, int status, string property)
    {
        DiscordStatusSettings settings = new() { Activity = activity, Status = status };

        AssertFailsFor(property, Validate(settings));
    }

    [Fact]
    public void AWebAddressForTheStreamPasses()
    {
        DiscordStatusSettings settings = new() { StreamUrl = new("https://example.com/stream") };

        Assert.True(Validate(settings).Succeeded);
    }

    [Fact]
    public void AStreamAddressWithAnotherSchemeFails()
    {
        DiscordStatusSettings settings = new() { StreamUrl = new("ssh://example.com/stream") };

        AssertFailsFor(nameof(DiscordStatusSettings.StreamUrl), Validate(settings));
    }
}
