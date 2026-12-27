using System;

using AzzyBot.Bot.Settings.Validators;
using AzzyBot.Data.Settings;

using Microsoft.Extensions.Options;

using Xunit;

namespace AzzyBot.Bot.Tests.Settings.Validators;

public sealed class DatabaseSettingsValidatorTests
{
    private readonly DatabaseSettingsValidator _validator = new();

    private static DatabaseSettings Create(int keyLength = 32)
        => new() { EncryptionKey = new(c: 'k', count: keyLength) };

    private ValidateOptionsResult Validate(DatabaseSettings settings)
        => _validator.Validate(name: null, settings);

    private static void AssertFailsFor(string property, ValidateOptionsResult result)
    {
        Assert.True(result.Failed);
        Assert.Contains(property, Assert.Single(result.Failures), StringComparison.Ordinal);
    }

    [Fact]
    public void TheDefaultSettingsWithAKeyPass()
        => Assert.True(Validate(Create()).Succeeded);

    [Theory]
    [InlineData(0)]
    [InlineData(31)]
    [InlineData(33)]
    public void AnEncryptionKeyOfTheWrongLengthFails(int length)
        => AssertFailsFor(nameof(DatabaseSettings.EncryptionKey), Validate(Create(length)));

    [Theory]
    [InlineData(0)]
    [InlineData(65535)]
    public void APortInsideTheRangePasses(int port)
    {
        DatabaseSettings settings = Create();
        settings.Port = port;

        Assert.True(Validate(settings).Succeeded);
    }

    [Theory]
    [InlineData(-1)]
    [InlineData(65536)]
    public void APortOutsideTheRangeFails(int port)
    {
        DatabaseSettings settings = Create();
        settings.Port = port;

        AssertFailsFor(nameof(DatabaseSettings.Port), Validate(settings));
    }

    [Theory]
    [InlineData(1)]
    [InlineData(63)]
    public void AUserNameInsideTheLimitsPasses(int length)
    {
        DatabaseSettings settings = Create();
        settings.User = new(c: 'u', count: length);

        Assert.True(Validate(settings).Succeeded);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(64)]
    public void AUserNameOutsideTheLimitsFails(int length)
    {
        DatabaseSettings settings = Create();
        settings.User = new(c: 'u', count: length);

        AssertFailsFor(nameof(DatabaseSettings.User), Validate(settings));
    }

    [Theory]
    [InlineData(1)]
    [InlineData(1000)]
    public void APasswordInsideTheLimitsPasses(int length)
    {
        DatabaseSettings settings = Create();
        settings.Password = new(c: 'p', count: length);

        Assert.True(Validate(settings).Succeeded);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(1001)]
    public void APasswordOutsideTheLimitsFails(int length)
    {
        DatabaseSettings settings = Create();
        settings.Password = new(c: 'p', count: length);

        AssertFailsFor(nameof(DatabaseSettings.Password), Validate(settings));
    }

    [Theory]
    [InlineData(1)]
    [InlineData(63)]
    public void ADatabaseNameInsideTheLimitsPasses(int length)
    {
        DatabaseSettings settings = Create();
        settings.DatabaseName = new(c: 'd', count: length);

        Assert.True(Validate(settings).Succeeded);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(64)]
    public void ADatabaseNameOutsideTheLimitsFails(int length)
    {
        DatabaseSettings settings = Create();
        settings.DatabaseName = new(c: 'd', count: length);

        AssertFailsFor(nameof(DatabaseSettings.DatabaseName), Validate(settings));
    }
}
