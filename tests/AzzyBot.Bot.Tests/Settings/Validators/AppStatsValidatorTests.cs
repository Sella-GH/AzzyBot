using System;

using AzzyBot.Bot.Settings;
using AzzyBot.Bot.Settings.Validators;

using Microsoft.Extensions.Options;

using Xunit;

namespace AzzyBot.Bot.Tests.Settings.Validators;

public sealed class AppStatsValidatorTests
{
    private readonly AppStatsValidator _validator = new();

    private ValidateOptionsResult Validate(AppStats settings)
        => _validator.Validate(name: null, settings);

    [Fact]
    public void TheDefaultStatsPass()
        => Assert.True(Validate(new()).Succeeded);

    [Theory]
    [InlineData(0)]
    [InlineData(7)]
    [InlineData(40)]
    public void ACommitUpToTheLimitPasses(int length)
    {
        AppStats settings = new() { Commit = new(c: 'a', count: length) };

        Assert.True(Validate(settings).Succeeded);
    }

    [Fact]
    public void ACommitAboveTheLimitFails()
    {
        AppStats settings = new() { Commit = new(c: 'a', count: 41) };

        ValidateOptionsResult result = Validate(settings);

        Assert.True(result.Failed);
        Assert.Contains(nameof(AppStats.Commit), Assert.Single(result.Failures), StringComparison.Ordinal);
    }
}
