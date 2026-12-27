using System;

using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Settings.Validators;

using Microsoft.Extensions.Options;

using Xunit;

namespace AzzyBot.Bot.Tests.Settings.Validators;

public sealed class MusicStreamingSettingsValidatorTests
{
    private readonly MusicStreamingSettingsValidator _validator = new();

    private ValidateOptionsResult Validate(MusicStreamingSettings settings)
        => _validator.Validate(name: null, settings);

    [Fact]
    public void TheDefaultSettingsPass()
        => Assert.True(Validate(new()).Succeeded);

    [Theory]
    [InlineData(0)]
    [InlineData(65535)]
    public void APortInsideTheRangePasses(int port)
    {
        MusicStreamingSettings settings = new() { LavalinkPort = port };

        Assert.True(Validate(settings).Succeeded);
    }

    [Theory]
    [InlineData(-1)]
    [InlineData(65536)]
    public void APortOutsideTheRangeFails(int port)
    {
        MusicStreamingSettings settings = new() { LavalinkPort = port };

        ValidateOptionsResult result = Validate(settings);

        Assert.True(result.Failed);
        Assert.Contains(nameof(MusicStreamingSettings.LavalinkPort), Assert.Single(result.Failures), StringComparison.Ordinal);
    }
}
